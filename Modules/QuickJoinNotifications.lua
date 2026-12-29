-- Let Blizzard qualify new queues and keep the Social button fully functional.
-- ShowToast itself is already too late: it changes the hit rect, plays a sound
-- and signals display in the same call.
local _, BFL = ...
if not BFL.IsMainline then return end

local Notifications = BFL:GetModule("Notifications")
local DB = BFL:GetModule("DB")
local Quick = {}
Notifications.quickJoin = Quick
local hooked, mode, processing, blocked

-- Native data is read only inside protected calls. Never use a restricted
-- result as evidence that the button is idle or a group has disappeared.
local function Read(value)
	if BFL:IsSecret(value) or (type(value) == "table" and issecrettable and issecrettable(value)) then
		error("restricted", 0)
	end
	return value
end

local function Allowed()
	return BFL.IsSocialQueueSupported() and BFL.IsSocialQueueEnabled() and BFL:IsFriendsTabAllowed(4)
end

local function Button()
	if not hooksecurefunc or not BFL.IsSocialQueueSupported() then return end
	local button = Read(_G.QuickJoinToastButton)
	if not button or (button.IsForbidden and Read(button:IsForbidden()) ~= false)
		or (button.HasAccessConstraints and Read(button:HasAccessConstraints()) ~= false)
		or (button.IsProtected and Read(button:IsProtected()) ~= false) then return end
	if button.ProcessUpdate and button.CheckShowToast and button.SetTimerFor and QuickJoinToastGroupMixin
		and QuickJoinToastGroupMixin.MarkAllAsDisplayed and QuickJoinToast_GetPriorityFromQueue
		and C_SocialQueue.GetGroupInfo and C_SocialQueue.GetGroupQueues and C_SocialQueue.GetGroupMembers
		and C_SocialQueue.SignalToastDisplayed then return button end
end

local function Ready()
	local button = Button()
	local config = Read(QUICK_JOIN_CONFIG)
	if button and button ~= blocked and Allowed() and Read(button:IsShown()) and config and Read(config.TOASTS_DISABLED) == false
		and Read(config.DELAY_DURATION) > 0 and Read(button.throttle) and Read(button.groups)
		and button.throttle.GetTimeOfThreshold and button.throttle.GetThresholdAtTime and button.throttle.OnToastShown
		and Read(button.groupsAwaitingDisplay) then return button end
end

function Quick.Available()
	local ok, button = pcall(Ready)
	return ok and button ~= nil
end

-- LFG listings and club info can be restricted independently of combat.
local function ChatLocked()
	return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
		and Read(C_ChatInfo.InChatMessagingLockdown()) ~= false
end

local function QueueLabel(kind, subtype)
	local L = BFL.L
	if kind == "lfglist" then return GROUP_FINDER or L.LFG_ACTIVITY end
	if kind == "pvp" then return L.ACTIVITY_PVP end
	if BFL:IsSecret(subtype) then return end
	if subtype then
		if subtype == LFG_SUBTYPEID_RAID then return RAID_FINDER or L.ACTIVITY_RAID end
		if subtype == LFG_SUBTYPEID_FLEXRAID then return FLEX_RAID or L.ACTIVITY_RAID end
		if subtype == LFG_SUBTYPEID_SCENARIO then return SCENARIOS or L.LFG_ACTIVITY end
		if subtype == LFG_SUBTYPEID_WORLDPVP then return WORLD_PVP or L.ACTIVITY_PVP end
	end
	return LOOKING_FOR_DUNGEON_PVEFRAME or LOOKING_FOR_DUNGEON or L.LFG_ACTIVITY
end

local function NeededRoles(tank, healer, damage)
	local L, roles = BFL.L, {}
	if not BFL:IsSecret(tank) and tank == true then roles[#roles + 1] = L.FRIEND_TAGS_BLIZZARD_TANK end
	if not BFL:IsSecret(healer) and healer == true then roles[#roles + 1] = L.FRIEND_TAGS_BLIZZARD_HEALER end
	if not BFL:IsSecret(damage) and damage == true then roles[#roles + 1] = L.FRIEND_TAGS_BLIZZARD_DAMAGER end
	return table.concat(roles, ", ")
end

-- Only activity metadata can reach the renderer. In particular a listing's
-- player-supplied title or comment must never become the activity label.
local function Activity(data)
	local kind = Read(data.queueType)
	if kind == "lfglist" then
		local result = Read(C_LFGList.GetSearchResultInfo(Read(data.lfgListID)))
		if not result or Read(result.isDelisted) then return end
		local activityID = Read(Read(result.activityIDs)[1])
		local info = Read(C_LFGList.GetActivityInfoTable(activityID, nil, Read(result.isWarMode)))
		if info and Read(info.showQuickJoinToast) == true and Read(info.ilvlSuggestion) then
			return Read(info.fullName) or Read(info.shortName), kind
		end
	elseif kind == "lfg" then
		local name, _, subtype = GetLFGDungeonInfo(Read(Read(data.lfgIDs)[1]))
		return Read(name), kind, subtype
	elseif kind == "pvp" then
		return Read(data.mapName) or BFL.L.ACTIVITY_PVP, kind
	end
end

-- Pin the actual new queue within the group. A replacement activity in the
-- same group must never inherit an older notification or selection.
local function FindQueue(guid, displayed, wanted, fields)
	local canJoin, count, tank, healer, damage = C_SocialQueue.GetGroupInfo(guid)
	if Read(canJoin) ~= true or Read(count) <= 0 then return end
	local queues = Read(C_SocialQueue.GetGroupQueues(guid))
	local best, highest = nil, 0
	for i = 1, #queues do
		local queue = Read(queues[i])
		local id = Read(queue.clientID)
		if type(id) == "number" and (not wanted or wanted == id) and Read(queue.eligible) == true
			and (not displayed or not Read(displayed[id])) then
			local label, kind, subtype = Activity(Read(queue.queueData))
			if type(label) == "string" and label ~= "" then
				local priority = Read(QuickJoinToast_GetPriorityFromQueue(queue))
				if priority > highest then
					best, highest = id, priority
					if fields then
						fields.activity, fields.queue = label, QueueLabel(kind, subtype)
					end
				end
			end
		end
	end
	-- Only the renderer needs optional roles. Read them at display time
	-- from the same snapshot used to confirm that the group is joinable.
	if best and fields then fields.roles = NeededRoles(tank, healer, damage) end
	return best
end

local function MembersReadable(guid)
	local members = Read(C_SocialQueue.GetGroupMembers(guid))
	if not members or #members == 0 then return false end
	for i = 1, #members do
		local member = Read(members[i])
		Read(member.guid)
		local clubID = Read(member.clubId)
		if clubID then
			if ChatLocked() then return false end
			local club = Read(C_Club.GetClubInfo(clubID))
			if club then Read(club.socialQueueingEnabled) end
		end
	end
	return true
end

local function TakeGroup(button, guid, pending)
	-- The second ProcessUpdate must be unable to dispatch a different group.
	if Read(next(pending)) ~= guid or Read(next(pending, guid)) ~= nil then return end
	if ChatLocked() or button ~= Ready() or Read(button.displayedToast) then return end
	-- Blizzard holds these entries until GROUP_LEFT. Acknowledge them while
	-- grouped too, but never schedule a card for an update received in a group.
	local grouped = Read(IsInGroup())
	if type(grouped) ~= "boolean" then return end
	local group = Read(button.groups[guid])
	if not group or Read(group.guid) ~= guid or Read(group:ShouldSuppressToast()) ~= false then return end
	local due, priority = Read(group:GetDelayUntil()), Read(group:GetPriority())
	local now = GetTime()
	if not due or due <= now or priority <= 0 then return end
	local id = FindQueue(guid, Read(group.displayedQueues))
	if not id or not MembersReadable(guid) then return end

	-- Use the same acknowledgement as Blizzard's initial roster snapshot.
	-- Refresh just this group so Blizzard removes the now zero-priority entry
	-- and cancels its own timer. Never write into the frame or replace a method.
	group:MarkAllAsDisplayed()
	button:ProcessUpdate(guid)
	if Read(button.displayedToast) or Read(button.nextToastUpdateTime) or Read(pending[guid])
		or Read(group:GetPriority()) ~= 0 or Read(Read(group.displayedQueues)[id]) ~= true then return end
	if not grouped then
		return { guid = guid, queueID = id, at = now, due = due, priority = priority }
	end
end

-- On handback only a restricted club may still need acknowledging. Pin the
-- old queue IDs so a new activity in that group is never marked by a retry.
local function MarkMuted(group, held)
	local guid = Read(group.guid)
	local queues = Read(C_SocialQueue.GetGroupQueues(guid))
	if not queues or #queues == 0 then return true end
	for i = 1, #queues do
		local id = Read(Read(queues[i]).clientID)
		if held and not held.ids[id] then return nil end
	end
	if not MembersReadable(guid) then
		if not held then
			held = { ids = {} }
			for i = 1, #queues do held.ids[Read(Read(queues[i]).clientID)] = true end
		end
		return false, held
	end
	group:MarkAllAsDisplayed()
	return true
end

local mutedGroups, heldGroups
local function Candidate(button, guid)
	if type(Read(guid)) ~= "string" or button ~= Button() then return end
	if mode == "off" then
		-- Do not read queue, club or listing data for incoming muted updates.
		-- Only groups that survive until handback need acknowledging.
		local group = Read(Read(button.groups)[guid])
		if group then mutedGroups[group] = true end
		return
	end
	-- Blizzard flags new activities, not ordinary refreshes of a displayed queue.
	local pending = Read(button.groupsAwaitingDisplay)
	if Read(pending[guid]) ~= true then return end
	local entry = TakeGroup(button, guid, pending)
	-- Wait for the native handoff before checking any other waiting groups.
	if entry then
		Notifications:QueueQuickJoin(entry)
	else
		Notifications:RetireQuickJoin(guid)
	end
end

-- Blizzard explicitly exposes QuickJoinToast_GetPriority for addon replacement.
-- Zero keeps the native button, events and queue count intact, without ever
-- starting the animation, sound or hit rectangle, even for instant toasts.
local mutedPriority, priorPriority
local function SetMuted(mute)
	if mutedPriority and not mute then
		if QuickJoinToast_GetPriority == mutedPriority then QuickJoinToast_GetPriority = priorPriority end
		mutedPriority, priorPriority, mutedGroups = nil, nil, nil
	elseif mute and not mutedPriority and type(QuickJoinToast_GetPriority) == "function" then
		local previous = QuickJoinToast_GetPriority
		local function Priority(...)
			if mutedPriority == Priority then return 0 end
			-- A later addon may still chain through this function after handback.
			return previous(...)
		end
		mutedGroups = setmetatable({}, { __mode = "k" })
		if heldGroups then
			for group in pairs(heldGroups) do mutedGroups[group] = true end
		end
		priorPriority, mutedPriority = previous, Priority
		QuickJoinToast_GetPriority = Priority
	end
end

-- Process pending groups as a batch: refreshing one group can show another
-- immediately. On handback, touch only the groups muted before the switch.
function Quick:FlushMuted(button, handingBack)
	if button ~= Button() then return end
	-- These groups received a positive priority before Off was selected.
	local pending = Read(button.groupsAwaitingDisplay)
	local groups = Read(button.groups)
	if mutedGroups then
		for guid in pairs(pending) do
			local group = Read(groups[Read(guid)])
			if group then mutedGroups[group] = true end
		end
	end
	local ready, retryGroups = {}, nil
	for group, saved in pairs(mutedGroups or heldGroups) do
		local guid = Read(group.guid)
		local waiting = Read(pending[guid])
		if Read(groups[guid]) == group and (waiting or (handingBack and Read(group:ShouldSuppressToast()) == false)) then
			local previous = saved ~= true and saved or nil
			local ok, marked, held = pcall(MarkMuted, group, previous)
			if ok and marked then
				if waiting then ready[#ready + 1] = guid end
			elseif held or (not ok and (not handingBack or previous)) then
				-- Retry a restricted read only while muted or while we still
				-- know which queue IDs belong to the previous selection.
				held = held or previous or {}
				if waiting then
					held.delay = GetTime() + 30
					group:DelayUntil(held.delay)
				end
				retryGroups = retryGroups or setmetatable({}, { __mode = "k" })
				retryGroups[group] = held
			elseif ok and waiting and previous and previous.delay and previous.delay == Read(group:GetDelayUntil()) then
				-- A replacement inherited our delay from a previously pending club.
				group:DelayUntil(GetTime() + Read(QUICK_JOIN_CONFIG.DELAY_DURATION))
				button:CheckShowToast()
			end
		end
	end
	heldGroups = retryGroups
	for _, guid in ipairs(ready) do button:ProcessUpdate(guid) end
	if heldGroups and not self.muteTimer then
		self.muteTimer = C_Timer.NewTimer(5, function()
			self.muteTimer = nil
			local ok, current = pcall(Button)
			if ok and current == button and heldGroups then
				processing = true
				pcall(self.FlushMuted, self, button, not mutedGroups)
				processing = nil
			end
		end)
	elseif not heldGroups and self.muteTimer then
		self.muteTimer:Cancel()
		self.muteTimer = nil
	end
end

local function CancelNative(button)
	button:SetTimerFor(nil)
	Quick:FlushMuted(button, false)
	if Read(button.displayedToast) and button.HideToast then
		button.FriendToToastAnim:Stop()
		button.ToastToToastAnim:Stop()
		button:HideToast()
	end
end

local function AfterUpdate(button, guid)
	if (not mode and not heldGroups) or processing or button ~= hooked then return end
	processing = true
	if heldGroups and not mutedGroups then pcall(Quick.FlushMuted, Quick, button, true) end
	if mode then pcall(Candidate, button, guid) end
	processing = nil
end

-- A saved preference may predate Blizzard's button. Retry only the
-- handoff, never the active toast or the Battle.net subscriptions.
local retry
local function WaitForButton()
	if not retry then
		retry = {}
		BFL:RegisterEventCallback("ADDON_LOADED", function(name)
			if name == "Blizzard_QuickJoin" then Quick.Apply() end
		end, 80, retry)
		BFL:RegisterEventCallback("SOCIAL_QUEUE_CONFIG_UPDATED", Quick.Apply, 80, retry)
		BFL:RegisterEventCallback("SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED", Quick.Apply, 80, retry)
		BFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", Quick.Apply, 80, retry)
	end
	retry.active = true
end

function Quick.Apply()
	mode = nil
	if retry then retry.active = false end
	local selected = DB:Get("toastQuickJoin")
	if mutedGroups and selected ~= "off" then
		local ok, button = pcall(Button)
		if ok and button then pcall(Quick.FlushMuted, Quick, button, true) end
	end
	SetMuted(selected == "off")
	if selected ~= "off" and selected ~= "bfl" then return end
	if selected == "off" and not mutedPriority then return WaitForButton() end
	-- The default Blizzard mode needs no hook. On handback the hook goes
	-- dormant as soon as any outstanding muted queues have been resolved.
	local ok, button = pcall(Button)
	if not ok or not button then return WaitForButton() end
	if selected == "off" then pcall(CancelNative, button) end
	if hooked ~= button then
		if not pcall(hooksecurefunc, button, "ProcessUpdate", AfterUpdate) then
			blocked = button
			return
		end
		blocked = nil
		hooked = button
	end
	mode = selected
end

-- Use the shared timer. NextEntry still enforces the original 12-second limit.
local function RetryAfterLock(entry)
	return math.max(entry.due, GetTime() + 0.5)
end

function Quick.Due(entry)
	if mode ~= "bfl" or not hooked then return end
	if ChatLocked() then return RetryAfterLock(entry) end
	if hooked ~= Ready() or Read(IsInGroup()) ~= false then return end
	local group = Read(hooked.groups[entry.guid])
	if not group or Read(group:ShouldSuppressToast()) ~= false
		or Read(Read(group.displayedQueues)[entry.queueID]) ~= true then return end
	-- A native card can outlast the lock. Never replay that group, but
	-- allow unrelated accepted activities to wait for the native card.
	local pending, displayed = Read(hooked.groupsAwaitingDisplay), Read(hooked.displayedToast)
	if Read(pending[entry.guid]) or (displayed and Read(displayed.guid) == entry.guid) then return end
	if displayed or Read(next(pending)) then return RetryAfterLock(entry) end
	if entry.priority < Read(QUICK_JOIN_CONFIG.THROTTLE_MIN_THRESHOLD) then return end
	local throttle = hooked.throttle
	local due = math.max(entry.due, Read(throttle:GetTimeOfThreshold(entry.priority)))
	if due <= GetTime() and Read(throttle:GetThresholdAtTime(GetTime())) > entry.priority then return end
	return due
end

local function MemberName(guid)
	local members = Read(C_SocialQueue.GetGroupMembers(guid))
	local friends = BFL:GetModule("FriendsList")
	local fallback
	for i = 1, #members do
		local player = Read(Read(members[i]).guid)
		local account = Read(C_BattleNet.GetAccountInfoByGUID(player))
		local id = friends:GetReadableInviteField(account, "bnetAccountID")
		if type(id) == "number" then
			local name = Notifications:OnlineName(id)
			if name then return name end
		elseif not fallback and not (BFL.StreamerMode and BFL.StreamerMode:ShouldMaskFriend(nil)) then
			local name, realm = BFL:GetModule("QuickJoin").GetSafePlayerInfoByGUID(player)
			if name then
				friends:UpdateSettingsCache()
				local view = setmetatable({ backgroundRoster = true }, { __index = friends })
				fallback = Read(view:GetDisplayName({
					type = "wow", connected = true, name = realm and realm ~= "" and name .. "-" .. realm or name,
				}))
			end
		end
	end
	return fallback or BFL.L.UNKNOWN
end

function Quick.Format(entry)
	local fields = { quickJoin = true }
	if not FindQueue(entry.guid, nil, entry.queueID, fields) then return end
	return MemberName(entry.guid), fields.activity, fields
end

function Quick.Displayed(entry)
	hooked.throttle:OnToastShown()
	C_SocialQueue.SignalToastDisplayed(entry.guid, entry.priority)
end

function Quick.Open(entry)
	if not Allowed() or not ShowBetterFriendsFrame or ShowBetterFriendsFrame(4) == false then return end
	-- Opening the tab synchronously refreshes its data provider. Match both
	-- the live queue and the resulting list, never a previously rendered row.
	local list = BFL:GetModule("QuickJoin")
	local ok, id = pcall(FindQueue, entry.guid, nil, entry.queueID)
	if ok and id then
		for _, guid in ipairs(list:GetAvailableGroups()) do
			if not BFL:IsSecret(guid) and guid == entry.guid then
				list:SelectGroup(guid)
				if list.ScrollToGroup then list:ScrollToGroup(guid) end
				return
			end
		end
	end
	list:SelectGroup(nil)
end
