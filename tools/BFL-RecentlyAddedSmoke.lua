-- Run from the repository root with lua tools/BFL-RecentlyAddedSmoke.lua.
local events, timers = {}, {}
local wow, bnet = {}, {}
local wowCount, bnetCount = 0, 0
local connected, enabled, now = true, true, 1000000
local shown, inCombat, wowReads = true, false, 0
BetterFriendsFrame = { IsShown = function() return shown end }
InCombatLockdown = function() return inCombat end
local db = {
	Get = function(_, key, default)
		if key == "enableRecentlyAddedGroup" then
			return enabled
		end
		return default
	end,
}
local module
local BFL = {
	RegisterModule = function(_, _, value)
		module = value
		return value
	end,
	GetModule = function(_, name)
		return name == "DB" and db or nil
	end,
	RegisterEventCallback = function(_, event, callback)
		events[event] = callback
	end,
	Compat = { GetBNetFriendInfo = function(i) return bnet[i] end },
	CanUseWoWFriendList = function() return true end,
	GetNumWoWFriends = function() return wowCount end,
	GetWoWFriendInfoByIndex = function(i) wowReads = wowReads + 1; return wow[i] end,
	NormalizeWoWFriendName = function(_, name) return name end,
	IsSecret = function() return false end,
	IsTitleFriend = function(info) return info.title end,
}
BNConnected = function() return connected end
BNGetNumFriends = function() return bnetCount end
time = function() return now end
wipe = function(t)
	for key in pairs(t) do
		t[key] = nil
	end
end
C_Timer = {
	NewTimer = function(_, callback)
		local timer = { callback = callback }
		function timer:Cancel()
			self.cancelled = true
		end
		timers[#timers + 1] = timer
		return timer
	end,
}
local function Settle()
	for _, timer in ipairs(timers) do
		if not timer.cancelled then
			timer.callback()
		end
	end
	timers = {}
end

BetterFriendlistDB = {}
assert(loadfile("Modules/RecentlyAdded.lua"))("BetterFriendlist", BFL)
module:Initialize()
Settle()
wowCount = 1
wow[1] = { name = "Existing-Realm" }
events.FRIENDLIST_UPDATE()
wowCount = 2
wow[2] = { name = "AlsoExisting-Realm" }
events.FRIENDLIST_UPDATE()
Settle()
assert(not module:IsFriendRecentlyAdded("wow_Existing-Realm"), "Late login data was counted as new")
assert(not module:IsFriendRecentlyAdded("wow_AlsoExisting-Realm"), "Partial startup data finalized the baseline")

wowCount = 0
events.FRIENDLIST_UPDATE()
wowCount = 1
events.FRIENDLIST_UPDATE()
wowCount = 2
events.FRIENDLIST_UPDATE()
assert(not module:IsFriendRecentlyAdded("wow_AlsoExisting-Realm"), "Temporarily missing friend was counted as new")
wowCount = 3
wow[3] = { name = "New-Realm" }
events.FRIENDLIST_UPDATE()
assert(module:IsFriendRecentlyAdded("wow_New-Realm"), "A genuine addition should be counted")
local originalTimestamp = module:GetTimestamp("wow_New-Realm")
now = now + 30
wowCount = 2
events.FRIENDLIST_UPDATE()
wowCount = 3
events.FRIENDLIST_UPDATE()
assert(module:GetTimestamp("wow_New-Realm") == originalTimestamp, "A temporary omission reset the age")

bnetCount = 3
bnet[1] = { battleTag = "Existing#1" }
bnet[2] = { title = true }
events.BN_FRIEND_LIST_SIZE_CHANGED()
Settle()
bnet[3] = { battleTag = "Existing#2" }
events.BN_FRIEND_INFO_CHANGED()
Settle()
assert(not module:IsFriendRecentlyAdded("bnet_Existing#2"), "An incomplete BNet list finalized the baseline")
bnetCount = 4
bnet[4] = { battleTag = "New#3" }
events.BN_FRIEND_LIST_SIZE_CHANGED()
assert(module:IsFriendRecentlyAdded("bnet_New#3"), "A genuine BNet addition should be counted")

connected = false
events.BN_DISCONNECTED()
bnetCount = 0
events.BN_FRIEND_LIST_SIZE_CHANGED()
Settle()
connected = true
events.BN_CONNECTED()
bnetCount = 4
events.BN_FRIEND_LIST_SIZE_CHANGED()
Settle()
assert(not module:IsFriendRecentlyAdded("bnet_Existing#1"), "Reconnect reset an existing friendship")
assert(module:GetTimestamp("bnet_New#3") == now, "Reconnect reset a recent friendship's age")

enabled = false
wowCount = 4
wow[4] = { name = "WhileDisabled-Realm" }
events.FRIENDLIST_UPDATE()
enabled = true
module:ResetTracking()
Settle()
assert(not module:IsFriendRecentlyAdded("wow_WhileDisabled-Realm"), "Enabling backdated a friendship")
BetterFriendlistDB.enableBetaFeatures = true
local beforeExpiry = BFL.SettingsVersion
now = now + 7 * 86400
events.FRIENDLIST_UPDATE()
assert(BFL.SettingsVersion > beforeExpiry, "group expiry reused a cached display")
local afterExpiry = BFL.SettingsVersion
events.FRIENDLIST_UPDATE()
assert(BFL.SettingsVersion == afterExpiry, "group expiry invalidated the display twice")
assert(#module:GetAllRecentFriendUIDs() == 0, "Expired timestamps should be pruned")
assert(BetterFriendlistDB.knownFriendUIDs["wow_New-Realm"], "Expiring a timestamp erased the identity")
assert(module:GetTimestamp("bnet_New#3"), "seven-day group expiry broke the 14-day filter")
now = now + 8 * 86400
events.FRIENDLIST_UPDATE()
assert(not module:GetTimestamp("bnet_New#3"), "filter history outlived its window")
local previewSettings = {
	Get = function(_, key, default)
		if key == "recentlyAddedDurationUnit" then return "days" end
		if key == "recentlyAddedDurationValue" then return 7 end
		return default
	end,
}
local duration = module:GetDurationSeconds(previewSettings)
assert(duration == 7 * 86400, "the seven-day comparison must use the selected unit")
assert(module:IsWithinDuration(2 * 3600, duration), "a friend added two hours ago remains in Recently Added")
assert(not module:IsWithinDuration(8 * 86400, duration), "a friend added eight days ago is outside the seven-day duration")
assert(not module:IsWithinDuration(duration, duration), "a timestamp exactly on the expiration boundary has expired")
shown, wowReads = false, 0
for _ = 1, 100 do events.FRIENDLIST_UPDATE() end
assert(wowReads == 0 and #timers == 1, "Closed-window status bursts queue one scan")
Settle()
assert(wowReads == wowCount, "Only one WoW snapshot is taken for the burst")

inCombat, wowReads = true, 0
wow[wowCount] = { name = "Replacement-Realm" }
for _ = 1, 100 do events.FRIENDLIST_UPDATE() end
assert(wowReads == 0 and #timers == 0, "Closed-window combat queues no scans")
inCombat = false
events.PLAYER_REGEN_ENABLED()
assert(wowReads == wowCount and module:IsFriendRecentlyAdded("wow_Replacement-Realm"),
	"A same-size roster change is observed after combat")

wowReads = 0
events.FRIENDLIST_UPDATE()
shown = true
module:FlushSourceUpdates()
Settle()
assert(wowReads == wowCount, "Opening flushes a queued scan exactly once")
-- F9. The client can report success on either side of the roster update.
-- Keep timers deterministic so the one-second baseline and grace period differ.
local secret, haveList, refreshes = {}, true, 0
local registered, listener = {}, nil
function CreateFrame()
	local frame = {}
	function frame:SetScript(_, callback) listener = callback end
	function frame:UnregisterAllEvents() wipe(registered) end
	return frame
end
function BFL.Compat.RegisterEvent(_, event) registered[event] = true; return true end
function BFL:NormalizeWoWFriendName(name)
	if not name or name == "" then return end
	return name:find("-", 1, true) and name:gsub("%s", "") or name .. "-Realm"
end
function BFL.CanUseWoWFriendList() return haveList end
function BFL:IsSecret(value) return rawequal(value, secret) end
function BFL:GetModule(name)
	if name == "DB" then return db end
	if name == "FriendsList" then
		return { ScheduleRefresh = function() refreshes = refreshes + 1 end }
	end
end
local messageLookups = 0
function GetGameMessageInfo(id)
	messageLookups = messageLookups + 1
	if id == 10 then return "ERR_FRIEND_ADDED_S" end
	if id == 11 then return "ERR_FRIEND_ALREADY_S" end
end
function GetTime() return now end
C_Timer.NewTimer = function(delay, callback)
	local timer = { due = now + delay, callback = callback }
	function timer:Cancel() self.cancelled = true end
	timers[#timers + 1] = timer
	return timer
end
local function advance(seconds)
	local untilTime = now + seconds
	while true do
		local first
		for i, timer in ipairs(timers) do
			if not timer.cancelled and timer.due <= untilTime and (not first or timer.due < timers[first].due) then
				first = i
			end
		end
		if not first then break end
		local timer = table.remove(timers, first)
		now = timer.due
		timer.callback()
	end
	now = untilTime
end
local function emit(event, ...)
	if registered[event] then listener(nil, event, ...) end
end
local template = "[%1$s] ist jetzt dein Freund."
local function start(format, initial, known)
	shown, inCombat, enabled, haveList = true, false, true, true
	wow, bnet, bnetCount, timers, refreshes = initial or {}, {}, 0, {}, 0
	wowCount = #wow
	ERR_FRIEND_ADDED_S = format or template
	BetterFriendlistDB = { knownFriendUIDs = known or {} }
	module:ResetTracking()
	advance(2)
	return BetterFriendlistDB.knownFriendUIDs
end
local function roster(...)
	wow, wowCount = { ... }, select("#", ...)
	events.FRIENDLIST_UPDATE()
end
local firstUID, oldUID = "wow_Fresh-Realm", "wow_Old-Realm"
local fresh, old = { name = "Fresh-Realm" }, { name = "Old" }
local success = "[Fresh] ist jetzt dein Freund."
local known = start()
advance(3600)
emit("CHAT_MSG_SYSTEM", success)
assert(not known[firstUID] and not module.ready.wow, "Confirmation alone created a friend or armed the baseline")
roster(old, fresh)
assert(known[firstUID] == now and known[oldUID] == true and not module.ready.wow,
	"Only the confirmed first character should get a date")
local firstDate = now
advance(1)
emit("UI_INFO_MESSAGE", 10, success)
assert(known[firstUID] == firstDate and module.ready.wow, "Duplicate confirmation reset a date")
advance(6)
assert(not next(registered), "Cold-start listeners survived the populated baseline")

known = start("%s added!")
roster(fresh)
advance(2)
assert(known[firstUID] == true and module.ready.wow)
emit("UI_ERROR_MESSAGE", 10, "Fresh-Realm added!")
assert(known[firstUID] == now and refreshes > 0, "Roster-first success after settlement did not refresh the group")
module:RemoveFriend(firstUID)
emit("CHAT_MSG_SYSTEM", "Fresh-Realm added!")
assert(known[firstUID] == true, "Repeated message undid removal")

known = start()
emit("UI_INFO_MESSAGE", 10, success)
roster(fresh, nil)
assert(not known[firstUID], "Partial list accepted")
roster(fresh, { name = "Fresh" })
assert(not known[firstUID], "Duplicate normalized identity accepted")
roster(fresh, { name = secret })
assert(not known[firstUID], "Unreadable name accepted")
roster(fresh, secret)
assert(not known[firstUID], "Unreadable row accepted")
roster(fresh, old)
assert(known[firstUID] == now and known[oldUID] == true, "Complete retry lost valid evidence")

known = start()
emit("CHAT_MSG_SYSTEM", success)
roster(fresh, { name = "Fresh-Different" })
assert(known[firstUID] == true and known["wow_Fresh-Different"] == true, "Short name guessed a realm")
known = start()
roster(fresh, { name = "Fresh-Different" })
emit("CHAT_MSG_SYSTEM", success)
assert(known[firstUID] == true, "Late short name guessed a realm")
emit("CHAT_MSG_SYSTEM", "[Fresh-Different] ist jetzt dein Freund.")
assert(known["wow_Fresh-Different"] == now, "Exact realm did not resolve a name collision")
roster(fresh)
assert(known[firstUID] == true, "Roster shrink reused ambiguous evidence")
emit("CHAT_MSG_SYSTEM", "[Fresh-Realm] ist jetzt dein Freund.")
assert(known[firstUID] == now, "Discarded ambiguous message blocked an exact match")
known = start()
local reads, lookups = wowReads, messageLookups
for _ = 1, 1000 do emit("UI_ERROR_MESSAGE", 15, "Other message") end
assert(messageLookups == lookups, "Looked up the ID for unrelated UI messages")
emit("CHAT_MSG_SYSTEM", secret)
emit("CHAT_MSG_SYSTEM", "Earlier " .. success)
emit("CHAT_MSG_SYSTEM", success .. "!")
emit("CHAT_MSG_SYSTEM", "[Fresh-Elsewhere] ist jetzt dein Freund.")
emit("UI_INFO_MESSAGE", 11, success)
emit("UI_ERROR_MESSAGE", 10, secret)
emit("UI_ERROR_MESSAGE", secret, success)
assert(wowReads == reads, "Unrelated messages polled the roster")
roster(fresh)
assert(known[firstUID] == true, "Secret, conflicting, partial or wrong realm confirmation accepted")
advance(7)
emit("CHAT_MSG_SYSTEM", success)
assert(known[firstUID] == true and not next(registered), "Stale evidence reclassified an old contact")

known = start()
emit("CHAT_MSG_SYSTEM", success)
advance(7)
roster(fresh)
assert(known[firstUID] == true, "Expired confirmation accepted")
module:ClearAll()
emit("CHAT_MSG_SYSTEM", success)
assert(known[firstUID] == true, "ClearAll was undone by delayed success")
known = start(nil, nil, { [firstUID] = true, [oldUID] = now - 60 })
local oldDate = known[oldUID]
emit("CHAT_MSG_SYSTEM", success)
emit("CHAT_MSG_SYSTEM", "[Old] ist jetzt dein Freund.")
roster(fresh, old)
assert(known[firstUID] == true and known[oldUID] == oldDate, "Existing or hidden record reassigned")

known = start()
module:IgnoreSyncedFriend("Fresh", "Fresh-Other", 30)
emit("CHAT_MSG_SYSTEM", success)
emit("CHAT_MSG_SYSTEM", "[Fresh-Other] ist jetzt dein Freund.")
roster(fresh, { name = "Fresh-Other" })
assert(known[firstUID] == true and known["wow_Fresh-Other"] == true, "Sync restoration counted as first add")
advance(31)
for _, transition in ipairs({ "ClearAll", "ResetTracking", "settle", "whileDisabled", "afterStartup" }) do
	known = start()
	if transition == "whileDisabled" then
		enabled = false
		module:ResetTracking()
	elseif transition == "afterStartup" then
		roster(old)
		advance(7)
	end
	module:IgnoreSyncedFriend("Fresh", "Fresh-Realm", 30)
	if transition == "whileDisabled" then
		enabled = true
		module:ResetTracking()
	elseif transition == "settle" then
		roster(old)
		advance(7)
	elseif transition ~= "afterStartup" then
		module[transition](module)
	end
	emit("CHAT_MSG_SYSTEM", success)
	roster(old, fresh)
	assert(known[firstUID] == true, "Sync suppression lost after " .. transition)
	advance(31)
	assert(not module.syncRestores and not module.restoreTimer, "Expired restore guard retained")
end
known = start()
shown = false
roster(fresh)
advance(5.5)
emit("CHAT_MSG_SYSTEM", success)
assert(known[firstUID] == now, "Hidden-list debounce lost a valid roster-first match")
known = start()
roster(fresh)
shown, inCombat = false, true
reads = wowReads
emit("CHAT_MSG_SYSTEM", success)
assert(known[firstUID] == true and wowReads == reads, "Closed combat performed a confirmation scan")
inCombat = false
events.PLAYER_REGEN_ENABLED()
assert(known[firstUID] == now, "Deferred match did not resume")
known = start()
emit("CHAT_MSG_SYSTEM", success)
local staleTimer = assert(module.confirmationTimer)
enabled = false
module:ResetTracking()
assert(not next(registered) and staleTimer.cancelled, "Tracking stayed active when disabled")
staleTimer.callback()
enabled = true
module:ResetTracking()
roster(fresh)
assert(known[firstUID] == true, "Pending evidence crossed the settings change")
known = start()
emit("CHAT_MSG_SYSTEM", success)
BetterFriendlistDB = {}
module:ResetTracking()
roster(fresh)
assert(BetterFriendlistDB.knownFriendUIDs[firstUID] == true, "Evidence crossed a profile change")
known = start()
haveList = false
emit("CHAT_MSG_SYSTEM", success)
roster(fresh)
assert(not known[firstUID], "Non-character list used as evidence")
known = start()
emit("CHAT_MSG_SYSTEM", success)
haveList = false
roster(fresh)
haveList = true
roster(fresh)
assert(known[firstUID] == true, "Evidence survived the character list becoming unavailable")
known = start("", {})
assert(not next(registered), "Missing template left a listener")
roster(fresh)
assert(known[firstUID] == true, "Missing template changed baseline behavior")
known = start("%s", {})
assert(not next(registered), "A bare placeholder matches arbitrary messages")
known = start(nil, { fresh })
assert(not next(registered) and known[firstUID] == true, "Populated login was reclassified")

io.write("Recently Added smoke passed\n")
