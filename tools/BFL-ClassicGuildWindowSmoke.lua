-- lua tools/BFL-ClassicGuildWindowSmoke.lua <repo> <Classic UI source>
-- Run Core's event and redirect handlers with Blizzard's Classic Guild shortcut.
-- The client owns protected panel operations and CVar persistence in live play.
local repo, source = assert(arg[1]), assert(arg[2])
local AddOns = dofile(repo .. "/tools/BFL-SmokeAddOns.lua")
local function native(path, pattern)
	local f = assert(io.open(AddOns(source) .. "/" .. path, "r"))
	local text = f:read("*a")
	f:close()
	return assert(text:match(pattern), path)
end
local tabs = native("Blizzard_UIPanels_Game/Classic/FriendsFrame.lua", "(FRIEND_TAB_FRIENDS = 1;.-FRIEND_TAB_RAID = 4;)")
local function noop() end
local function fixture(flavor, toc, initial, failure, db)
	local bfl, events, queue, registered = {}, {}, {}, {}
	local s = { writes = 0, notices = 0, refreshes = 0, modern = 0, legacy = 0, value = initial }
	-- Core already listens for world entry and combat end. Simulate a client
	-- that rejects a second subscription without dropping the original one.
	function events:RegisterEvent(name)
		if registered[name] then return false end
		registered[name] = true
		return true
	end
	function events:IsEventRegistered(name) return registered[name] == true end
	function events:SetScript(key, fn) self[key] = fn end
	function s:fire(name, ...)
		if events:IsEventRegistered(name) then events:OnEvent(name, ...) end
	end
	function s:flush()
		local pending = queue
		queue = {}
		for _, callback in ipairs(pending) do callback() end
		assert(#queue == 0, "CVar checks must not schedule themselves")
	end
	local function legacy(tab)
		assert(tab == 3 and bfl.AllowBlizzardFriendsFrame, "guild fallback must bypass the Social redirect")
		s.legacy = s.legacy + 1
		if s.throwNative then error("native callback failed") end
	end
	local env = setmetatable({
		BetterFriendlistDB = db or { showWelcomeMessage = false },
		BFL_L = { CLASSIC_GUILD_UI_NOTICE = "localized notice" },
		GetBuildInfo = function() return "", "", "", toc end,
		CreateColor = noop, CreateFrame = function() return events end,
		C_AddOns = { GetAddOnMetadata = noop },
		C_Timer = { After = function(_, fn) queue[#queue + 1] = fn end },
		InCombatLockdown = function() return s.combat end,
		issecretvalue = function(value) return value == "secret" end,
		SlashCmdList = {}, StaticPopupDialogs = {}, OKAY = "OK",
		Kiosk = { IsEnabled = function() return false end },
		UnitFactionGroup = function() return "Horde" end,
		IsCommunitiesUIDisabledByTrialAccount = function() return false end,
		CommunitiesFrame_IsEnabled = function() return true end,
		BNConnected = function() return true end,
		C_Club = { IsRestricted = function() return 0 end },
		Enum = { ClubRestrictionReason = { None = 0 } },
		ToggleCommunitiesFrame = function() s.modern = s.modern + 1 end,
		FriendsFrame = { IsShown = function() return false end },
		ToggleFriendsFrame = legacy, OpenFriendsFrame = legacy,
		FriendsFrame_UpdateGuildTabVisibility = function() s.refreshes = s.refreshes + 1 end,
		C_CVar = {},
	}, { __index = _G })
	env._G, s.env, s.db = env, env, env.BetterFriendlistDB
	function env.C_CVar.GetCVarBool(key)
		assert(key == "useClassicGuildUI")
		return s.value
	end
	function env.C_CVar.SetCVar(key, value)
		s.writes = s.writes + 1
		assert(key == "useClassicGuildUI" and value == "0" and not s.combat)
		if failure == "error" then error("denied") end
		if failure == "rejected" then return false end
		if failure == "unchanged" then return true end
		if failure == "unreadable" then s.value = "secret"; return true end
		s.value = false
		s:fire("CVAR_UPDATE", key, value)
		return true
	end
	function env.StaticPopup_Show(which)
		local info = env.StaticPopupDialogs[which]
		assert(not s.combat and s.world and info.text == env.BFL_L.CLASSIC_GUILD_UI_NOTICE)
		if s.busy then return nil end
		s.notices = s.notices + 1
		return {}
	end
	if flavor then
		local toggle = native("Blizzard_UIParent/" .. flavor .. "/UIParent.lua", "(function ToggleGuildFrame%(%).-\nend)")
		assert(load(tabs .. "\n" .. toggle, "@UIParent.lua", "t", env))()
	end
	assert(loadfile(repo .. "/Core.lua", "t", env))("BetterFriendlist", bfl)
	bfl.FinalizeLocales = noop
	bfl.LoadSkinCompanions = noop
	bfl.LoadBuiltinSkin = noop
	function bfl:HandleFriendsFrameRedirect(_, tab) s.social = tab end
	s:fire("ADDON_LOADED", "BetterFriendlist")
	s:fire("PLAYER_LOGIN")
	function s:enter()
		self.world = true
		self:fire("PLAYER_ENTERING_WORLD", true, false)
		self:flush()
	end
	return s
end

-- Re-enabling BetterFriendlist after manually selecting the legacy UI on Era.
local oldProfile = { showWelcomeMessage = false, classicGuildUIWarningShown = true }
local enabled = fixture("Vanilla", 11509, true, nil, oldProfile)
assert(enabled.writes == 1 and enabled.value == false and enabled.notices == 0)
enabled:enter()
assert(enabled.env.StaticPopupDialogs.BFL_CLASSIC_GUILD_UI_WARNING, "Era did not register the Guild notice after world entry")
assert(enabled.notices == 1 and oldProfile.classicGuildUINoticeShown)
enabled:enter()
assert(enabled.notices == 1)

for flavor, toc in pairs({ Vanilla = 11509, TBC = 20506, Wrath = 38002, Cata = 40402 }) do
	local s = fixture(flavor, toc, true)
	assert(s.writes == 1 and not s.value and s.notices == 0)
	s:enter()
	s.env.ToggleGuildFrame()
	assert(s.notices == 1 and s.db.classicGuildUINoticeShown and s.modern == 1)
	s.value = true
	s:fire("CVAR_UPDATE", "useClassicGuildUI", "1")
	s:fire("CVAR_UPDATE", "useclassicguildui", "1")
	s:flush()
	assert(not s.value and s.writes == 2 and s.notices == 1)
	s.value = true -- No event delivered before pressing the Guild shortcut.
	s.env.ToggleGuildFrame()
	s.env.OpenFriendsFrame(s.env.FRIEND_TAB_GUILD)
	assert(not s.social and s.modern == 3 and s.notices == 1 and s.writes == 3)
	s.env.ToggleFriendsFrame(1)
	assert(s.social == 1)
	local reload = fixture(flavor, toc, true, nil, s.db)
	reload:enter()
	assert(reload.writes == 1 and reload.notices == 0)
end

for _, failure in ipairs({ "rejected", "error", "unchanged", "unreadable" }) do
	local s = fixture("Vanilla", 11509, true, failure)
	s:enter()
	s.env.ToggleGuildFrame()
	assert(s.legacy == 1 and not s.social and s.modern == 0)
	assert(s.refreshes == 0 and s.notices == 0 and s.db.classicGuildUINoticeShown == nil)
	s.throwNative = true
	assert(not pcall(s.env.ToggleGuildFrame))
	s.env.ToggleFriendsFrame(1)
	assert(s.social == 1, "native error must not leave the redirect disabled")
end

-- Existing Era installs may already have the separate window and the old warning flag.
local existing = { showWelcomeMessage = false, classicGuildUIWarningShown = true }
local era = fixture("Vanilla", 11509, false, nil, existing)
era:enter()
era:enter()
assert(era.writes == 0 and era.notices == 1 and existing.classicGuildUINoticeShown)
local reopened = fixture("Vanilla", 11509, false, nil, existing)
reopened:enter()
assert(reopened.notices == 0 and reopened.writes == 0)

local locked = fixture("Vanilla", 11509, false)
locked.combat = true
locked:enter()
assert(locked.notices == 0 and not locked.db.classicGuildUINoticeShown)
locked.combat = false
locked:fire("PLAYER_REGEN_ENABLED")
locked:flush()
assert(locked.notices == 1 and locked.db.classicGuildUINoticeShown)

local s = fixture("TBC", 20506, false)
s.busy = true
s:enter()
assert(s.writes == 0 and s.notices == 0)
s.combat, s.value = true, true
s:fire("CVAR_UPDATE", "useClassicGuildUI", "1")
s:flush()
s.env.ToggleGuildFrame()
assert(s.writes == 0 and s.notices == 0 and not s.social and s.legacy == 0)
s.combat, s.busy = false, true
s:fire("PLAYER_REGEN_ENABLED")
s:flush()
assert(s.writes == 1 and s.notices == 0 and not s.db.classicGuildUINoticeShown)
local retry = fixture("TBC", 20506, false, nil, s.db)
retry:enter()
assert(retry.notices == 1 and retry.writes == 0)

for _, toc in ipairs({ 50504, 120105, 16001 }) do
	local other = fixture(toc == 50504 and "Mists" or nil, toc, true)
	other:enter()
	other:fire("CVAR_UPDATE", "useClassicGuildUI", "1")
	other:flush()
	assert(other.writes == 0 and other.notices == 0)
	if toc == 50504 then
		other.env.ToggleGuildFrame()
		assert(other.modern == 1)
	else
		other.env.ToggleFriendsFrame(3)
		assert(other.social == 3)
	end
end
io.write("Classic Guild window, CVar recovery, native fallback and one-time notice passed\n")
