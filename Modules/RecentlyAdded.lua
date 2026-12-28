-- Modules/RecentlyAdded.lua
-- Tracks newly added friends and manages the "Recently Added" builtin group

local ADDON_NAME, BFL = ...
local RecentlyAdded = BFL:RegisterModule("RecentlyAdded", {})

local function GetDB()
	return BFL:GetModule("DB")
end

-- ========================================
-- Duration Calculation
-- ========================================

function RecentlyAdded:GetDurationSeconds(settings)
	local DB = settings or GetDB()
	if not DB then
		return 604800 -- 7 days fallback
	end
	local unit = DB:Get("recentlyAddedDurationUnit", "days")
	local value = DB:Get("recentlyAddedDurationValue", 7)
	if unit == "days" then
		return value * 86400
	elseif unit == "hours" then
		return value * 3600
	elseif unit == "minutes" then
		return value * 60
	end
	return value * 86400 -- fallback to days
end

-- ========================================
-- Query API
-- ========================================

function RecentlyAdded:IsWithinDuration(age, duration)
	return age < duration
end

function RecentlyAdded:GetTimestamp(friendUID)
	local known = BetterFriendlistDB and BetterFriendlistDB.knownFriendUIDs
	local stamp = known and known[friendUID]
	if type(stamp) == "number" then return stamp end
end

function RecentlyAdded:IsFriendRecentlyAdded(friendUID)
	if not friendUID then
		return false
	end
	local PreviewMode = BFL:GetModule("PreviewMode")
	if PreviewMode and PreviewMode.GetMockRecentlyAddedTimestamp then
		local timestamp = PreviewMode:GetMockRecentlyAddedTimestamp(friendUID)
		if timestamp then
			return self:IsWithinDuration(time() - timestamp, self:GetDurationSeconds())
		end
	end
	local ts = self:GetTimestamp(friendUID)
	if not ts then
		return false
	end
	return self:IsWithinDuration(time() - ts, self:GetDurationSeconds())
end

function RecentlyAdded:GetAllRecentFriendUIDs()
	local result = {}
	local PreviewMode = BFL:GetModule("PreviewMode")
	if PreviewMode and PreviewMode.GetMockRecentlyAddedUIDs then
		local previewUIDs = PreviewMode:GetMockRecentlyAddedUIDs()
		if previewUIDs then
			for _, friendUID in ipairs(previewUIDs) do
				if self:IsFriendRecentlyAdded(friendUID) then
					result[#result + 1] = friendUID
				end
			end
			return result
		end
	end
	if not BetterFriendlistDB then
		return result
	end
	local known = BetterFriendlistDB.knownFriendUIDs
	if not known then
		return result
	end
	local duration = self:GetDurationSeconds()
	local now = time()
	for uid, ts in pairs(known) do
		if type(ts) == "number" and (now - ts) < duration then
			table.insert(result, uid)
		end
	end
	return result
end

-- ========================================
-- Removal API
-- ========================================

function RecentlyAdded:RemoveFriend(friendUID)
	if not friendUID or not BetterFriendlistDB then
		return
	end
	if self.confirmations then self.confirmations.pending[friendUID] = nil end
	if self:GetTimestamp(friendUID) then BetterFriendlistDB.knownFriendUIDs[friendUID] = true end
	BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
end

function RecentlyAdded:ClearAll()
	if not BetterFriendlistDB then
		return
	end
	if self.confirmations then wipe(self.confirmations.pending) end
	for uid, value in pairs(BetterFriendlistDB.knownFriendUIDs or {}) do
		if type(value) == "number" then BetterFriendlistDB.knownFriendUIDs[uid] = true end
	end
	BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
end

-- ========================================
-- Snapshot Diffing
-- ========================================

-- Return nil when any expected identity is still loading or unreadable.
local function BuildBNetSnapshot()
	local getInfo = BFL.Compat and BFL.Compat.GetBNetFriendInfo
	if not BNGetNumFriends or not getInfo or (BNConnected and not BNConnected()) then
		return
	end

	local snapshot = {}
	local count = BNGetNumFriends()
	if BFL:IsSecret(count) or type(count) ~= "number" then
		return
	end
	for i = 1, count do
		local accountInfo = getInfo(i)
		local battleTag = accountInfo and accountInfo.battleTag
		if not BFL:IsSecret(battleTag) and type(battleTag) == "string" and battleTag ~= "" then
			snapshot["bnet_" .. battleTag] = true
		elseif not (accountInfo and BFL.IsTitleFriend and BFL.IsTitleFriend(accountInfo)) then
			return
		end
	end
	return snapshot
end

-- A zero count is not evidence that login has finished. While the first
-- populated snapshot settles, pair one explicit success with one new UID.
-- Neither half of this short-lived evidence can arm the baseline.
local MATCH_SECONDS = 5

local function StopConfirmationWatch(self)
	if not self.confirmations then return end
	if self.confirmationTimer then
		self.confirmationTimer:Cancel()
		self.confirmationTimer = nil
	end
	self.confirmationFrame:UnregisterAllEvents()
	self.confirmations = nil
end

local function RemoveExpired(entries)
	local now, deadline = GetTime()
	for uid, entry in pairs(entries) do
		if entry.expires <= now then
			entries[uid] = nil
		else
			deadline = math.min(deadline or entry.expires, entry.expires)
		end
	end
	return deadline and deadline - now
end

local function ExpireEvidence(self, watch)
	if self.confirmations ~= watch then return end
	self.confirmationTimer = nil
	local delay = RemoveExpired(watch.pending)
	if delay then
		self.confirmationTimer = C_Timer.NewTimer(delay, function() ExpireEvidence(self, watch) end)
	elseif self.ready.wow then
		StopConfirmationWatch(self)
	end
end

local function Remember(self, uid, evidence)
	local watch = self.confirmations
	evidence.expires = GetTime() + MATCH_SECONDS
	watch.pending[uid] = evidence
	if not self.confirmationTimer then
		self.confirmationTimer = C_Timer.NewTimer(MATCH_SECONDS, function() ExpireEvidence(self, watch) end)
	end
end

-- In-flight Global Sync calls outlive the displayed list and profile. They
-- can only suppress an addition and expire with the sync retry cooldown.
local function ExpireRestores(self)
	self.restoreTimer = nil
	local delay = RemoveExpired(self.syncRestores)
	if delay then
		self.restoreTimer = C_Timer.NewTimer(delay, function() ExpireRestores(self) end)
	else
		self.syncRestores = nil
	end
end

function RecentlyAdded:IgnoreSyncedFriend(name, key, cooldown)
	-- Tracking may be enabled between dispatch and the server response.
	self.syncRestores = self.syncRestores or {}
	-- A connected realm's suffix may be omitted from the request.
	for _, value in ipairs({ name, key }) do
		local identity = BFL:NormalizeWoWFriendName(value)
		if identity then
			local uid = "wow_" .. identity
			if self.confirmations then self.confirmations.pending[uid] = nil end
			self.syncRestores[uid] = { expires = GetTime() + cooldown }
		end
	end
	if not self.restoreTimer then
		self.restoreTimer = C_Timer.NewTimer(cooldown, function() ExpireRestores(self) end)
	end
end

local function IsRestoring(self, uid)
	local entry = self.syncRestores and self.syncRestores[uid]
	return entry and GetTime() < entry.expires
end

local function OnConfirmation(_, event, first, second)
	local self = RecentlyAdded
	local watch = self.confirmations
	if not watch then return end
	local text = first
	if event ~= "CHAT_MSG_SYSTEM" then text = second end
	if BFL:IsSecret(text) or type(text) ~= "string" then return end
	local prefix, suffix = watch.prefix, watch.suffix
	if text:sub(1, #prefix) ~= prefix or text:sub(#text - #suffix + 1) ~= suffix then return end
	if event ~= "CHAT_MSG_SYSTEM" then
		if BFL:IsSecret(first) or type(first) ~= "number" then return end
		if GetGameMessageInfo then
			local ok, id = pcall(GetGameMessageInfo, first)
			if not ok or BFL:IsSecret(id) or (id and id ~= "ERR_FRIEND_ADDED_S") then return end
		end
	end
	local name = text:sub(#prefix + 1, #text - #suffix)
	if name == "" or name:find("[|%c]") then return end
	if not BFL.CanUseWoWFriendList() then return StopConfirmationWatch(self) end
	local identity = BFL:NormalizeWoWFriendName(name)
	if not identity then return end
	local uid = "wow_" .. identity
	local shortPrefix = not name:find("[%s%-]") and ("wow_" .. name .. "-")
	local entry = watch.pending[uid]
	if entry and entry.expires <= GetTime() then entry = nil end
	if IsRestoring(self, uid) or (entry and entry.confirmed) then return end
	local known = BetterFriendlistDB and BetterFriendlistDB.knownFriendUIDs
	if not known then return end
	if entry and entry.seen and known[uid] == true then
		-- Recheck membership against a fresh snapshot, respecting combat deferral.
		entry.confirmed, entry.shortPrefix = true, shortPrefix
		if self:ShouldDeferSourceUpdates() then
			self.pendingSources.wow = true
		else
			self:PerformSnapshotDiff("wow")
		end
	elseif not known[uid] and not self.ready.wow then
		Remember(self, uid, { confirmed = true, shortPrefix = shortPrefix })
	end
end

local function StartConfirmationWatch(self)
	local format = ERR_FRIEND_ADDED_S
	if self.confirmations or BFL:IsSecret(format) or type(format) ~= "string" then return end
	local first, last = format:find("%%s")
	if not first then first, last = format:find("%%1%$s") end
	if not first then return end
	local prefix, suffix = format:sub(1, first - 1), format:sub(last + 1)
	local literal = prefix .. suffix
	if not literal:find("%S") or literal:find("%%") then return end

	if not self.confirmationFrame then
		self.confirmationFrame = CreateFrame("Frame")
		self.confirmationFrame:SetScript("OnEvent", OnConfirmation)
	end
	self.confirmations = { prefix = prefix, suffix = suffix, pending = {} }
	for _, event in ipairs({ "CHAT_MSG_SYSTEM", "UI_INFO_MESSAGE", "UI_ERROR_MESSAGE" }) do
		BFL.Compat.RegisterEvent(self.confirmationFrame, event)
	end
end

local function HasConfirmedAddition(entry, uid, snapshot, previous)
	if not entry.confirmed or (previous and not (entry.seen and previous == true)) then
		return false
	end
	-- A bare name normalizes to the local realm, but the message may have
	-- omitted the suffix of a different friend on a connected realm.
	local prefix = entry.shortPrefix
	if prefix then
		for other in pairs(snapshot) do
			if other ~= uid and other:sub(1, #prefix) == prefix then
				entry.confirmed, entry.shortPrefix = nil, nil
				return false
			end
		end
	end
	return true
end

local function BuildWoWSnapshot()
	if not (BFL.CanUseWoWFriendList and BFL.CanUseWoWFriendList()) then
		StopConfirmationWatch(RecentlyAdded)
		return
	end

	local count = BFL.GetNumWoWFriends()
	if BFL:IsSecret(count) or type(count) ~= "number" then return end
	local snapshot = {}
	for i = 1, count do
		local friendInfo = BFL.GetWoWFriendInfoByIndex(i)
		if BFL:IsSecret(friendInfo) or type(friendInfo) ~= "table"
			or (issecrettable and issecrettable(friendInfo)) or (canaccesstable and not canaccesstable(friendInfo)) then
			return
		end
		local name = friendInfo.name
		local normalizedName = not BFL:IsSecret(name) and type(name) == "string" and BFL:NormalizeWoWFriendName(name)
		if not normalizedName or snapshot["wow_" .. normalizedName] then
			return
		end
		snapshot["wow_" .. normalizedName] = true
	end
	return snapshot
end

local snapshotBuilders = { bnet = BuildBNetSnapshot, wow = BuildWoWSnapshot }

-- Compare current snapshot against stored known UIDs and record new friends
function RecentlyAdded:PerformSnapshotDiff(source, settleBaseline)
	if not BetterFriendlistDB then
		return
	end

	local DB = GetDB()
	if not DB then
		return
	end

	-- Only run if the feature is enabled
	if not DB:Get("enableRecentlyAddedGroup", false) then
		return
	end

	-- Ensure tables exist
	if not BetterFriendlistDB.knownFriendUIDs then
		BetterFriendlistDB.knownFriendUIDs = {}
	end
	local knownUIDs = BetterFriendlistDB.knownFriendUIDs
	local now = time()
	local changed, confirmed = false, false

	for kind, buildSnapshot in pairs(snapshotBuilders) do
		if not source or source == kind then
			local snapshot = buildSnapshot()
			self.incomplete[kind] = snapshot == nil
			if snapshot then
				if kind == "wow" and not self.ready.wow and not next(snapshot) then
					StartConfirmationWatch(self)
				end
				local watch = kind == "wow" and self.confirmations
				for uid in pairs(snapshot) do
					local entry = watch and watch.pending[uid]
					if entry and entry.expires <= GetTime() then entry = nil end
					if kind == "wow" and not knownUIDs[uid] and IsRestoring(self, uid) then
						knownUIDs[uid] = true
					elseif entry and HasConfirmedAddition(entry, uid, snapshot, knownUIDs[uid]) then
						knownUIDs[uid] = now
						watch.pending[uid] = nil
						changed, confirmed = true, true
					elseif not knownUIDs[uid] then
						if self.ready[kind] then
							knownUIDs[uid] = now
							changed = true
						else
							knownUIDs[uid] = true
							if watch then Remember(self, uid, { seen = true }) end
						end
					end
				end
				-- A startup zero can mean the service has yet to load. Wait for
				-- a populated list before treating unknown identities as additions.
				if settleBaseline and next(snapshot) then
					self.ready[kind] = true
					if watch and not next(watch.pending) then StopConfirmationWatch(self) end
				end
			end
		end
	end

	-- Snapshot absence alone cannot confirm that a friendship ended.
	-- Keep known identities so partial lists cannot turn them into new friends.
	-- Keep dates for the 14-day beta filter without extending group visibility.
	local duration = self:GetDurationSeconds()
	local retention = BetterFriendlistDB.enableBetaFeatures and math.max(duration, 14 * 86400) or duration
	-- A retained timestamp can leave the group before it leaves the filter.
	if self.nextGroupExpiry and now >= self.nextGroupExpiry then changed = true end
	local nextExpiry
	for uid, ts in pairs(knownUIDs) do
		if type(ts) == "number" then
			if now - ts >= retention then
				knownUIDs[uid] = true
				changed = true
			elseif now - ts < duration then
				nextExpiry = math.min(nextExpiry or math.huge, ts + duration)
			end
		end
	end
	self.nextGroupExpiry = nextExpiry

	if changed then
		BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
		if confirmed and BetterFriendsFrame and BetterFriendsFrame:IsShown() then
			local list = BFL:GetModule("FriendsList")
			if list and list.ScheduleRefresh then list:ScheduleRefresh("filter", 0) end
		end
	end
end

-- ========================================
-- Initialization
-- ========================================

function RecentlyAdded:UpdateSource(source)
	local DB = GetDB()
	if not DB or not DB:Get("enableRecentlyAddedGroup", false) then
		return
	end

	self:PerformSnapshotDiff(source)
	if self.ready[source] then
		return
	end

	-- Allow successive startup updates to settle before finalizing the baseline.
	if self.baselineTimers[source] then
		self.baselineTimers[source]:Cancel()
	end
	local timer = C_Timer.NewTimer(1, function()
		self.baselineTimers[source] = nil
		if self:ShouldDeferSourceUpdates() then
			self.pendingSources[source] = true
			return
		end
		self:PerformSnapshotDiff(source, true)
	end)
	self.baselineTimers[source] = timer
end

function RecentlyAdded:ShouldDeferSourceUpdates()
	return InCombatLockdown and InCombatLockdown()
		and not (BetterFriendsFrame and BetterFriendsFrame:IsShown())
end

function RecentlyAdded:FlushSourceUpdates()
	if self.sourceTimer then
		self.sourceTimer:Cancel()
		self.sourceTimer = nil
	end
	if not self.pendingSources or self:ShouldDeferSourceUpdates() then
		return
	end
	for source in pairs(self.pendingSources) do
		self.pendingSources[source] = nil
		self:UpdateSource(source)
	end
end

function RecentlyAdded:OnSourceEvent(source)
	local DB = GetDB()
	if not DB or not DB:Get("enableRecentlyAddedGroup", false) then
		return
	end
	if BetterFriendsFrame and BetterFriendsFrame:IsShown() then
		self.pendingSources[source] = nil
		self:UpdateSource(source)
		return
	end

	-- Status bursts can contain real additions, including same-size roster
	-- changes. Coalesce whole-roster reads without relying on a count match.
	self.pendingSources[source] = true
	if not self.sourceTimer and not self:ShouldDeferSourceUpdates() then
		self.sourceTimer = C_Timer.NewTimer(1, function()
			self.sourceTimer = nil
			self:FlushSourceUpdates()
		end)
	end
end

function RecentlyAdded:Initialize()
	self.ready = {}
	self.incomplete = {}
	self.baselineTimers = {}
	self.pendingSources = {}
	self:ResetTracking()

	-- Update timestamps before FriendsList builds its display list (priority 10).
	BFL:RegisterEventCallback("FRIENDLIST_UPDATE", function()
		self:OnSourceEvent("wow")
	end, 5)
	BFL:RegisterEventCallback("BN_FRIEND_LIST_SIZE_CHANGED", function()
		self:OnSourceEvent("bnet")
	end, 5)
	BFL:RegisterEventCallback("BN_FRIEND_INFO_CHANGED", function()
		if not self.ready.bnet or self.incomplete.bnet then
			self:OnSourceEvent("bnet")
		end
	end, 5)
	BFL:RegisterEventCallback("BN_CONNECTED", function()
		self:OnSourceEvent("bnet")
	end, 5)
	BFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", function()
		self:FlushSourceUpdates()
	end, 5)
	BFL:RegisterEventCallback("BN_DISCONNECTED", function()
		self.pendingSources.bnet = nil
		self.ready.bnet = nil
		if self.baselineTimers.bnet then
			self.baselineTimers.bnet:Cancel()
			self.baselineTimers.bnet = nil
		end
	end, 5)
end

function RecentlyAdded:ResetTracking()
	if not self.ready then return end
	StopConfirmationWatch(self)
	if self.sourceTimer then self.sourceTimer:Cancel(); self.sourceTimer = nil end
	for _, timer in pairs(self.baselineTimers) do timer:Cancel() end
	wipe(self.baselineTimers)
	wipe(self.pendingSources)
	wipe(self.incomplete)
	self.nextGroupExpiry = nil
	wipe(self.ready)
	self:UpdateSource("wow")
	self:UpdateSource("bnet")
end
