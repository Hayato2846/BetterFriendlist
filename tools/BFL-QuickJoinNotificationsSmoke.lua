-- lua tools/BFL-QuickJoinNotificationsSmoke.lua . [path/to/Blizzard_QuickJoin/QuickJoinToast.lua]
-- The optional source runs Blizzard's actual group selection, timer and throttle.
local root = arg[1] or "."
local checks, hooks, now, combat, locked, grouped = 0, 0, 0, false, false, false
local data, timers, signals, values, modules = {}, {}, {}, {}, {}
local visible, shown, native, selected, scrolled, opened, hits = nil, 0, 0, nil, nil, nil, 0
local restricted = setmetatable({}, { __index = function() error("read secret table") end })
local function check(value, label)
	checks = checks + 1
	assert(value, label)
end
local function noOp() end
function issecrettable(value) return value == restricted end
function GetTime() return now end
function InCombatLockdown() return combat end
function IsInGroup() return grouped end
function IsGuildMember() return false end
function GetAverageItemLevel() return 500 end
function UnitHonorLevel() return 11 end
function CreateFromMixins(mixin)
	local result = {}
	for key, fn in pairs(mixin) do result[key] = fn end
	return result
end
function hooksecurefunc(frame, key, callback)
	local original = frame[key]
	hooks = hooks + 1
	frame[key] = function(...)
		original(...)
		callback(...)
	end
end
C_Timer = { NewTimer = function(delay, callback)
	local timer = { due = now + delay, callback = callback }
	function timer:Cancel() timers[self] = nil end
	timers[timer] = true
	return timer
end }
local function advance(delta)
	local finish = now + delta
	for _ = 1, 25 do
		local first
		for timer in pairs(timers) do
			if timer.due <= finish and (not first or timer.due < first.due) then first = timer end
		end
		if not first then now = finish return end
		now, timers[first] = first.due, nil
		first.callback()
	end
	error("stale native or addon timer loop")
end

local BFL = { IsMainline = true, L = {
	ACTIVITY_PVP = "PvP", UNKNOWN = "Unknown", FRIEND_TAGS_BLIZZARD_TANK = "Tank",
	FRIEND_TAGS_BLIZZARD_HEALER = "Heiler", FRIEND_TAGS_BLIZZARD_DAMAGER = "DPS",
} }
local callbacks = {}
function BFL:RegisterEventCallback(event, handler, _, gate)
	assert(not callbacks[event], "duplicate retry handler")
	callbacks[event] = function(...)
		if not gate or gate.active then handler(...) end
	end
end
local function fire(event, ...)
	if callbacks[event] then callbacks[event](...) end
end
function BFL:RegisterModule(key, module) modules[key] = module return module end
function BFL:GetModule(key) return modules[key] end
local secret, secretChecks = {}, 0
function BFL:IsSecret(value)
	if value == secret then secretChecks = secretChecks + 1 return true end
	return false
end
BFL.Compat = { GetClientSubIcon = noOp }
function BFL.ShouldHideGameActivity(level) return BFL.StreamerMode:ShouldMaskFriend(level) end
function BFL.GetGameName() return "World of Warcraft" end
BFL.GetGameActivity = noOp
function BFL.IsSocialQueueSupported() return BFL.IsMainline end
function BFL.IsSocialQueueEnabled() return not BFL.disabled end
function BFL:IsFriendsTabAllowed(tab) return tab == 4 and not BFL.rule end
BFL.StreamerMode = {
	ShouldMaskFriend = function(self) return self.mask end,
	IsActive = function(self) return self.mask end,
}
modules.DB = { Get = function(_, key) return values[key] end }
modules.FriendsList = {
	GetReadableInviteField = function(_, record, key) return record and record[key] end,
	UpdateSettingsCache = noOp,
	GetDisplayName = function(self, friend)
		assert(self.backgroundRoster and not friend.accountName and not friend.note)
		return friend.characterName or "Masked"
	end,
	GetFormatGameName = function() return "WoW" end,
}
modules.QuickJoin = {
	GetAvailableGroups = function() return C_SocialQueue.GetAllGroups() end,
	SelectGroup = function(_, guid) selected = guid end,
	ScrollToGroup = function(_, guid) scrolled = guid end,
}
function ShowBetterFriendsFrame(tab) opened = tab end
local account = {
	bnetAccountID = 5, battleTag = "Mira#123", isFriend = true, accountName = "Private", note = "Hidden",
	gameAccountInfo = { isOnline = true, characterName = "Mira", clientProgram = "WoW" },
}
local function getAccount() return account end
C_BattleNet = {
	GetGameAccountInfoByGUID = getAccount, GetAccountInfoByGUID = getAccount, GetAccountInfoByID = getAccount,
}
C_ChatInfo = { InChatMessagingLockdown = function() return locked end }
C_GuildInfo = { GuildRoster = noOp }
local tank, healer, damage, groupReads = false, false, false, 0
GROUP_FINDER, LOOKING_FOR_DUNGEON_PVEFRAME = "Gruppensuche", "Dungeonbrowser"
RAID_FINDER, SCENARIOS, WORLD_PVP = "Schlachtzugsbrowser", "Szenarien", "Welt-PvP"
LFG_SUBTYPEID_RAID, LFG_SUBTYPEID_SCENARIO, LFG_SUBTYPEID_FLEXRAID, LFG_SUBTYPEID_WORLDPVP = 3, 4, 5, 6
FLEX_RAID = "Flex"
function GetLFGDungeonInfo(id)
	-- Blizzard scores Raid Finder using the twentieth return (minimum gear).
	return (table.unpack or unpack)({ "Activity " .. id, 1, id, [20] = 480 }, 1, 20)
end
C_SocialQueue = {
	GetAllGroups = function()
		local groups = {}
		for guid in pairs(data) do groups[#groups + 1] = guid end
		return groups
	end,
	GetGroupInfo = function(guid)
		groupReads = groupReads + 1
		if data[guid] then return true, 1, tank, healer, damage end
	end,
	GetGroupQueues = function(guid) return data[guid] end,
	GetGroupMembers = function() return { { guid = "player" } } end,
	SignalToastDisplayed = function(guid, priority)
		assert(priority > 0)
		signals[guid] = (signals[guid] or 0) + 1
	end,
}
C_LFGList = {
	GetSearchResultInfo = function() return { activityIDs = { 7 }, name = "Sensitive listing" } end,
	GetActivityInfoTable = function()
		return { showQuickJoinToast = true, fullName = "Dungeon", ilvlSuggestion = 0 }
	end,
}

if arg[2] then
	assert(loadfile(arg[2]))()
else
	-- Portable minimal fixture for contributors without a local UI checkout.
	QuickJoinToastGroupMixin = {}
	function QuickJoinToastGroupMixin:GetPriority() return self.priority end
	function QuickJoinToastGroupMixin:GetDelayUntil() return self.due end
	function QuickJoinToastGroupMixin:DelayUntil(t) self.due = t end
	function QuickJoinToastGroupMixin:ShouldSuppressToast() return false end
	function QuickJoinToastGroupMixin:MarkAllAsDisplayed()
		self.displayedQueues[data[self.guid][1].clientID] = true
		self.priority = 0
	end
	QuickJoinToastThrottleMixin = {}
	function QuickJoinToastThrottleMixin:Init() self.untilTime = now end
	function QuickJoinToastThrottleMixin:GetTimeOfThreshold() return self.untilTime end
	function QuickJoinToastThrottleMixin:GetThresholdAtTime() return 0 end
	function QuickJoinToastThrottleMixin:OnToastShown() self.untilTime = now + 2 end
	function QuickJoinToast_GetPriorityFromQueue(queue)
		return queue.eligible and (queue.queueData.queueType == "pvp" and 10 or 20) or 0
	end
	function QuickJoinToast_GetPriority(group, queues)
		local item = queues[1]
		return group.displayedQueues[item.clientID] and 0 or QuickJoinToast_GetPriorityFromQueue(item)
	end
	QuickJoinToastMixin = { CheckShowToast = noOp }
	function QuickJoinToastMixin:SetTimerFor(t)
		assert(not t)
		for _, group in pairs(self.groups) do
			if group.timer then group.timer:Cancel() end
		end
	end
	function QuickJoinToastMixin:ProcessUpdate(guid)
		local item = data[guid] and data[guid][1]
		if not item then self.groups[guid] = nil return end
		local group = self.groups[guid] or CreateFromMixins(QuickJoinToastGroupMixin)
		self.groups[guid] = group
		group.guid, group.displayedQueues = guid, group.displayedQueues or {}
		group.priority = QuickJoinToast_GetPriority(group, data[guid], {})
		if group.priority == 0 then
			self.groupsAwaitingDisplay[guid] = nil
			if group.timer then group.timer:Cancel() end
		elseif not self.groupsAwaitingDisplay[guid] then
			self.groupsAwaitingDisplay[guid] = true
			group.due = now + 1
			if IsInGroup() then return end
			local timer = C_Timer.NewTimer(1, function() self:ShowToast(group, group.priority) end)
			group.timer = timer
		end
	end
	function QuickJoinToastMixin:OnEvent(event)
		if event ~= "GROUP_LEFT" then return end
		for guid in pairs(self.groupsAwaitingDisplay) do
			local group = self.groups[guid]
			if group.due <= now then self:ShowToast(group, group.priority) end
		end
	end
end
QUICK_JOIN_CONFIG = {
	TOASTS_DISABLED = false, DELAY_DURATION = 1, THROTTLE_INITIAL_THRESHOLD = 0,
	THROTTLE_PRIORITY_SPIKE = 30, THROTTLE_DECAY_TIME = 3, THROTTLE_MIN_THRESHOLD = 1,
	THROTTLE_PVP_HONOR_THRESHOLD = 10, THROTTLE_PVP_PRIORITY_NORMAL = 10,
	THROTTLE_RF_ILVL_SCALING_ABOVE = 0.1, THROTTLE_RF_PRIORITY_ABOVE = 20,
	THROTTLE_LFGLIST_PRIORITY_DEFAULT = 20, PLAYER_FRIEND_VALUE = 0, QUEUE_MULTIPLIER = 1, PLAYER_MULTIPLIER = 1,
}
local button = CreateFromMixins(QuickJoinToastMixin)
QuickJoinToastButton = button
button.groups, button.groupsAwaitingDisplay = {}, {}
button.QueueCount = { SetText = noOp }
button.throttle = CreateFromMixins(QuickJoinToastThrottleMixin)
button.throttle:Init()
function button:IsForbidden() return self.blocked or false end
function button:IsShown() return true end
if arg[2] then
	-- Exercise the native visual, hit rectangle, sound and signal together.
	button.ToastActiveAnim = { Stop = noOp }
	button.Toast = { Text = { SetText = noOp }, GetWidth = function() return 301 end }
	button.FriendToToastAnim = { Play = noOp, Stop = noOp }
	button.ToastToToastAnim = { Stop = noOp }
	button.ToastToFriendAnim = { Play = function() button:ToastToFriendFinished() end }
	button.GetCurrentText, button.UpdateQueueIcon = noOp, noOp
	function button:SetHitRectInsets() hits = hits + 1 end
	SOUNDKIT = { UI_71_SOCIAL_QUEUEING_TOAST = 9 }
	function PlaySound(sound)
		assert(sound == 9)
		native = native + 1
	end
else
	function button:ShowToast(group, priority)
		native, hits = native + 1, hits + 1
		self.displayedToast = group
		C_SocialQueue.SignalToastDisplayed(group.guid, priority)
	end
end
local function update(guid, id, listed)
	if id then
		data[guid] = { { clientID = id, eligible = true, queueData = listed and { queueType = "lfglist", lfgListID = 3 }
			or { queueType = "pvp", mapName = "Arena" } } }
	end
	button:ProcessUpdate(guid)
end
assert(loadfile(root .. "/Modules/Notifications.lua"))("BetterFriendlist", BFL)
local module = modules.Notifications
function module:HideToast() visible = nil end
function module:ShowToast(_, name, detail, live, fields)
	assert(not visible and live)
	visible, shown = { name = name, detail = detail, fields = fields }, shown + 1
end
local function choose(mode)
	values.toastQuickJoin = mode
	module:ApplySettings("toastQuickJoin")
end
local originalPriority = QuickJoinToast_GetPriority
local loadQuick = assert(loadfile(root .. "/Modules/QuickJoinNotifications.lua"))
BFL.IsMainline = false
loadQuick("BetterFriendlist", BFL)
check(not module:CanSelect("toastQuickJoin") and not module.quickJoin, "Classic path")
BFL.IsMainline = true
loadQuick("BetterFriendlist", BFL)
module:OnPlayerLogin()
check(hooks == 0 and not next(callbacks) and not next(timers) and module:CanSelect("toastQuickJoin"), "default is dormant")
check(QuickJoinToast_GetPriority == originalPriority, "default replaced native priority")
BFL.disabled = true
check(not module:CanSelect("toastQuickJoin"), "unavailable Group Finder")
BFL.disabled, BFL.rule = nil, true
check(not module:CanSelect("toastQuickJoin"), "game rule")
BFL.rule, button.blocked = nil, true
check(not module:CanSelect("toastQuickJoin"), "forbidden button")
button.blocked, QUICK_JOIN_CONFIG.DELAY_DURATION = nil, 0
check(not module:CanSelect("toastQuickJoin"), "instant dispatch cannot be separated")
QUICK_JOIN_CONFIG.DELAY_DURATION = 1
QuickJoinToastButton = nil
choose("off")
choose("blizzard")
QuickJoinToastButton = button
fire("ADDON_LOADED", "Blizzard_QuickJoin")
check(hooks == 0, "returning to Blizzard cancels deferred takeover")
QuickJoinToastButton = nil
choose("bfl")
QuickJoinToastButton = button
fire("ADDON_LOADED", "OtherAddon")
check(hooks == 0, "unrelated addon triggered deferred takeover")
fire("ADDON_LOADED", "Blizzard_QuickJoin")
check(hooks == 1, "late Social button did not activate saved choice")
button.blocked = true
choose("bfl")
fire("SOCIAL_QUEUE_CONFIG_UPDATED")
button.blocked = false
fire("SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED")
fire("PLAYER_REGEN_ENABLED")
check(hooks == 1, "availability changes duplicated hook")
update("login", 1)
advance(6)
update("login")
check(not visible and not next(timers) and native == 0, "login group replay")
for index, mode in ipairs({ "off", "bfl" }) do
	choose(mode)
	local guid = "other-" .. mode
	grouped = true
	update(guid, 12 + index)
	advance(1.2)
	check(not visible and not signals[guid], mode .. " quiet while grouped")
	grouped = false
	button:OnEvent("GROUP_LEFT", 1, "mygroup")
	check(not visible and not signals[guid] and native == 0 and hits == 0 and not button.groupsAwaitingDisplay[guid],
		mode .. " replayed a grouped update on GROUP_LEFT")
end
grouped = true
update("left-early", 15)
grouped = false
button:OnEvent("GROUP_LEFT", 1, "mygroup")
advance(1.2)
check(not visible and not signals["left-early"] and native == 0, "late group card after leaving before delay")
healer = secret
update("first", 2)
update("first")
advance(0.9)
check(not visible and not next(button.groupsAwaitingDisplay), "native delay and ownership")
check(secretChecks == 0, "role fields consumed during native qualification")
tank, damage = true, true
advance(0.2)
check(visible and visible.name == "Mira" and visible.fields.quickJoin and visible.detail == "Arena", "group card")
check(secretChecks == 1 and visible.fields.queue == "PvP" and visible.fields.roles == "Tank, DPS",
	"late, readable role flags only")
check(shown == 1 and native == 0 and hits == 0 and signals.first == 1, "one display and signal")
combat = true
module:OnQuickJoinClick()
check(opened == 4 and selected == "first" and scrolled == "first", "combat click selects by GUID only")
check(secretChecks == 1, "click inspected role fields")
combat = false
advance(4)
update("low", 3)
update("high", 4, true)
tank, healer, damage = false, true, false
advance(1.1)
check(visible and visible.detail == "Dungeon" and signals.high == 1 and not signals.low, "priority and safe activity")
check(visible.fields.queue == "Gruppensuche" and visible.fields.roles == "Heiler", "localized listing and recovered role")
data.high, scrolled = nil, nil
module:OnQuickJoinClick()
check(not selected and not scrolled and not visible, "expired click clears selection and honors throttle")
BFL.StreamerMode.mask = true
healer = false
advance(2.1)
check(visible and visible.name == "Masked" and signals.low == 1, "throttle decay and late privacy check")
check(visible.fields.roles == "", "stale role flags")
BFL.StreamerMode.mask = nil
module:Dismiss()
advance(4)
update("gone", 5)
data.gone = nil
update("gone")
advance(2)
check(not visible and not signals.gone, "stale group")
update("masked", 6)
data.masked = restricted
advance(2)
check(not visible and not signals.masked, "restricted queue")
data.masked = nil
update("cancel", 7)
choose("off")
update("quiet", 8)
advance(2)
check(not visible and not signals.cancel and not signals.quiet and not next(timers), "cancel and silence")
combat, locked = true, true
update("muted-chat", 81, true)
update("muted-other", 82)
advance(2)
check(not visible and native == 0 and hits == 0 and not next(timers) and not next(button.groupsAwaitingDisplay),
	"Off leaked a native toast, hit rectangle or sound under chat restrictions")
locked = false
update("muted-combat", 83)
advance(2)
check(not visible and native == 0 and not signals["muted-combat"], "Off leaked a combat toast")
combat = false
choose("bfl")
check(QuickJoinToast_GetPriority == originalPriority, "priority not restored for BetterFriendlist")
update("mixed", 9)
values.toastOnline = "bfl"
BNToastFrame = { RegisterEvent = noOp, UnregisterEvent = noOp, IsEventRegistered = function() return false end }
module:Receive("BN_FRIEND_ACCOUNT_ONLINE", 5)
advance(0.3)
check(visible and visible.fields.character == "Mira" and not visible.fields.quickJoin, "presence bypasses delay")
advance(1)
check(not signals.mixed, "never overlap")
module:Dismiss()
check(visible and visible.fields.quickJoin and signals.mixed == 1, "shared queue")
module:Dismiss()
values.toastOnline = nil
advance(4)
-- Combat alone neither hands the group back nor postpones its display.
for i, guid in ipairs({ "combat-arrival", "combat-delay" }) do
	combat = i == 1
	update(guid, 50 + i)
	advance(0.5)
	combat = true
	advance(0.6)
	check(visible and visible.detail == "Arena" and signals[guid] == 1 and native == 0, "lost " .. guid)
	module:Dismiss()
	combat = false
	update(guid)
	advance(4)
	check(not visible and not next(timers) and signals[guid] == 1 and native == 0, "duplicate after " .. guid)
end
update("chat", 53)
advance(0.5)
combat, locked, groupReads = true, true, 0
advance(1.2)
check(not visible and not signals.chat and groupReads == 0, "read or showed a group during chat lockdown")
locked = false
advance(1.1)
check(visible and visible.detail == "Arena" and signals.chat == 1, "lost group after chat lockdown in combat")
module:Dismiss()
combat = false
update("chat")
advance(4)
check(not visible and not next(timers) and signals.chat == 1 and native == 0, "duplicate after chat lockdown")
combat = true
update("combat-switch", 54)
advance(1.1)
check(visible and visible.detail == "Arena", "missing combat card before replacement")
update("combat-switch", 55, true)
check(not visible, "stale combat card was not retired")
advance(3)
check(visible and visible.detail == "Dungeon" and signals["combat-switch"] == 2 and native == 0,
	"replacement during combat should use BetterFriendlist")
module:Dismiss()
combat = false
advance(4)
for _, action in ipairs({ "gone", "expired", "disabled", "joined" }) do
	local guid = "delayed-" .. action
	update(guid, 57)
	locked = true
	advance(1.2)
	if action == "gone" then data[guid] = nil
	elseif action == "expired" then advance(6) advance(6)
	elseif action == "disabled" then choose("off")
	elseif action == "joined" then grouped = true end
	locked = false
	advance(2)
	check(not visible and not signals[guid] and not next(timers), "stale retry: " .. action)
	grouped = false
	if action == "disabled" then choose("bfl") end
end
-- A group can replace its queue without changing the group GUID.
update("switch", 41)
advance(1.1)
check(visible and visible.detail == "Arena" and signals.switch == 1, "initial activity")
update("switch")
check(visible and visible.detail == "Arena" and signals.switch == 1, "duplicate displaced the visible card")
update("switch", 42, true)
check(not visible and signals.switch == 1, "replaced activity is still visible or bypassed the delay")
update("switch")
advance(0.5)
check(not visible, "replacement bypassed native delay")
advance(3)
check(visible and visible.detail == "Dungeon" and signals.switch == 2, "lost replacement activity")
module:OnQuickJoinClick()
check(selected == "switch" and scrolled == "switch", "replacement click did not target the new queue")
update("switch")
advance(4)
check(not visible and signals.switch == 2 and native == 0, "replacement activity replayed")
update("switch-again", 43)
advance(1.1)
update("other-waiting", 44)
update("switch-again", 45, true)
advance(3)
check(visible and visible.detail == "Dungeon" and signals["switch-again"] == 2, "replacement lost priority")
module:Dismiss()
advance(3)
check(visible and signals["other-waiting"] == 1, "other group lost during replacement")
module:Dismiss()
advance(4)
choose("blizzard")
update("quiet")
update("muted-chat")
update("muted-other")
update("native", 10)
advance(1.1)
check(hooks == 1 and native == 1 and hits == 1 and signals.native == 1 and not visible and not signals.quiet
	and not signals["muted-chat"] and not signals["muted-other"] and not button.groupsAwaitingDisplay["muted-chat"]
	and not button.groupsAwaitingDisplay["muted-other"], "clean handback")
button.displayedToast = nil
button.groupsAwaitingDisplay.native = nil
advance(4)
choose("bfl")
locked = true
update("lockdown", 11)
advance(1.1)
check(native == 2 and hits == 2 and signals.lockdown == 1 and not visible, "restricted access stays native")
locked = false
button.displayedToast = nil
button.groupsAwaitingDisplay.lockdown = nil
for _, case in ipairs({ "grouped", "pending", "chat" }) do
	advance(4)
	local guid = "replace-" .. case
	local before = native
	update(guid, 61)
	local waiting = case == "pending"
	advance(waiting and 0.4 or 1.1)
	check(waiting or (visible and visible.detail == "Arena"), "missing original card: " .. case)
	grouped, locked = case == "grouped", case ~= "grouped"
	update(guid, 62, true)
	check(not visible and not module.timer, "stale activity on handoff: " .. case)
	advance(3)
	check(native == before + (grouped and 0 or 1) and not visible, "native replacement: " .. case)
	grouped, locked = false, false
	button.displayedToast = nil
	button.groupsAwaitingDisplay[guid] = nil
end
-- The native replacement can outlast the lock. Other accepted groups must
-- wait for it to clear without losing their own chance to display.
advance(4)
update("handoff", 71)
advance(1.1)
check(visible and visible.detail == "Arena", "handoff setup")
update("waiting", 72, true)
locked = true
update("handoff", 73, true)
advance(0.5)
locked = false
advance(3)
check(not visible and button.displayedToast and signals.handoff == 2, "native replacement did not win")
button.displayedToast = nil
button.groupsAwaitingDisplay.handoff = nil
advance(2)
check(visible and signals.waiting == 1 and signals.handoff == 2, "other group lost during native handoff")
module:Dismiss()
advance(4)
check(not next(timers) and not visible, "native handoff left a timer or duplicate")
-- Switching Off also retires work that was still queued by Blizzard.
choose("blizzard")
local beforeMute = native
update("queued-first", 91)
update("queued-second", 92)
advance(0.5)
combat = true
choose("off")
advance(2)
check(not visible and native == beforeMute and not next(timers) and not next(button.groupsAwaitingDisplay),
	"Off left native timers or pending groups")
QUICK_JOIN_CONFIG.DELAY_DURATION = 0
button.blocked, locked = true, true
update("instant", 93)
advance(2)
check(native == beforeMute and not next(timers) and not signals.instant, "Off requires accessible button or delay")
QUICK_JOIN_CONFIG.DELAY_DURATION = 1
button.blocked, locked, combat = false, false, false
choose("blizzard")
check(QuickJoinToast_GetPriority == originalPriority, "native priority not restored for Blizzard")
update("queued-first")
update("queued-second")
advance(2)
check(not visible and native == beforeMute, "muted pending groups replayed after handback")
update("unmuted", 94)
advance(2)
check(native == beforeMute + 1 and signals.unmuted == 1, "Blizzard remained muted")
if arg[2] then
	choose("off")
	check(not button.displayedToast and hits == native + 1, "Off did not close the active native card and hit rectangle")
	choose("blizzard")
else
	button.displayedToast, button.groupsAwaitingDisplay.unmuted = nil, nil
end
advance(4)
update("before-lock", 95)
locked = true
choose("off")
advance(1.2)
update("during-lock", 96)
advance(2)
check(native == beforeMute + 1 and not next(button.groupsAwaitingDisplay), "queued before chat lockdown leaked on Off")
locked = false
choose("blizzard")
local getMembers = C_SocialQueue.GetGroupMembers
function C_SocialQueue.GetGroupMembers(guid)
	if guid == "club" then return { { guid = "player", clubId = 33 } } end
	return getMembers(guid)
end
local restrictedReads = 0
C_Club = { GetClubInfo = function()
	if locked then restrictedReads = restrictedReads + 1 return restricted end
	return { socialQueueingEnabled = true }
end }
update("club", 101)
advance(0.5)
locked = true
choose("off")
advance(1.2)
update("club-peer", 102)
button:OnEvent("GROUP_LEFT", 1, "other")
advance(2)
check(restrictedReads == 0 and not signals.club and native == beforeMute + 1, "restricted club leaked on Off")
locked = false
advance(6)
check(not next(timers) and not next(button.groupsAwaitingDisplay) and not signals.club,
	"Off left a pending club or timer after restrictions lifted")
choose("blizzard")
update("club", 103)
locked = true
choose("off")
locked = false
choose("blizzard")
advance(6)
check(not next(timers) and not next(button.groupsAwaitingDisplay) and not signals.club,
	"switching back before the mute retry left a pending club or timer")
for index, target in ipairs({ "blizzard", "bfl" }) do
	choose("off")
	update("club", 110 + index)
	locked = true
	choose(target)
	locked = false
	update("club")
	advance(2)
	check(not visible and not signals.club and not next(timers), target .. " replayed a muted club on refresh")
end
choose("blizzard")
update("club", 120)
advance(0.5)
locked = true
choose("off")
advance(2)
choose("bfl")
locked = false
advance(2)
button:OnEvent("GROUP_LEFT", 1, "other")
advance(5)
check(not visible and not signals.club and not next(timers), "muted club replayed on GROUP_LEFT after handback")
choose("off")
update("club", 121)
locked = true
choose("bfl")
locked = false
update("club", 122, true)
advance(1.2)
check(visible and visible.detail == "Dungeon" and signals.club == 1, "handback swallowed a new club activity")
module:Dismiss()
advance(6)
choose("off")
local muted = QuickJoinToast_GetPriority
local function chained(...) return muted(...) end
QuickJoinToast_GetPriority = chained
choose("blizzard")
check(QuickJoinToast_GetPriority == chained, "handback replaced another addon's hook")
update("after-chain", 97)
advance(2)
check(native == beforeMute + 2 and signals["after-chain"] == 1, "chained priority remained muted")
button.displayedToast, button.groupsAwaitingDisplay["after-chain"] = nil, nil
advance(4)
data.finder = {
	{ clientID = 30, eligible = true, queueData = { queueType = "pvp", mapName = "Other queue" } },
	{ clientID = 31, eligible = true, queueData = { queueType = "lfg", lfgIDs = {} } },
}
for _, case in ipairs({
	{ 1, "Dungeonbrowser" }, { 3, "Schlachtzugsbrowser" }, { 4, "Szenarien" }, { 5, "Flex" }, { 6, "Welt-PvP" },
}) do
	data.finder[2].queueData.lfgIDs[1] = case[1]
	groupReads = 0
	local _, label, fields = module.quickJoin.Format({ guid = "finder", queueID = 31 })
	check(fields and fields.queue == case[2] and fields.activity == label and label == "Activity " .. case[1],
		"wrong queue source " .. case[2])
	check(groupReads == 1, "role formatting requested a second group snapshot")
end
io.write(("PASS: Quick Join notifications (%d checks, %s)\n"):format(checks, arg[2] and "Blizzard source" or "fixture"))
