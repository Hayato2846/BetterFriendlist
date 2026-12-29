local _, BFL = ...
local GlobalSync = {}
BFL.GlobalSync = GlobalSync

-- Constants
local MODULE_NAME = "GlobalSync"
local BATCH_SIZE = 5 -- Number of friends to add per tick to avoid throttling
local ADD_RETRY_DELAY = 30
local MAX_ADD_DISPATCHES = 2

local function IsSecret(value)
	return BFL.IsSecret and BFL:IsSecret(value)
end

local function IsName(value)
	return not IsSecret(value) and type(value) == "string" and value ~= ""
end

local function MatchesName(left, right)
	return IsName(left) and IsName(right) and left:lower() == right:lower()
end

local function GetFaction()
	local faction = UnitFactionGroup("player")
	return faction
end

local function HasRegionalNames()
	return BFL.AreRegionalUniqueNamesEnabled and BFL.AreRegionalUniqueNamesEnabled()
end

function GlobalSync:GetFriendKey(name, realm)
	if not IsName(name) then
		return nil
	end
	if HasRegionalNames() or name:find("-", 1, true) then
		return name
	end
	return IsName(realm) and (name .. "-" .. realm) or nil
end

function GlobalSync:GetFriendNameAndRealm(key)
	if not IsName(key) then
		return nil
	end
	if HasRegionalNames() then
		return key
	end
	return key:match("^([^%-]+)%-(.+)$")
end

local function GetFriendCount()
	local ok, count = pcall(BFL.GetNumWoWFriends)
	if ok and not IsSecret(count) and type(count) == "number" then
		return count
	end
end

local function IsReadableTable(value)
	return not IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local function GetReadableFriend(index)
	local ok, info = pcall(BFL.GetWoWFriendInfoByIndex, index)
	if ok and IsReadableTable(info) and IsName(info.name) then
		return info
	end
end

function GlobalSync:IsAvailable()
	if C_BattleNet and C_BattleNet.AreTitleFriendsEnabled then
		local ok, enabled = pcall(C_BattleNet.AreTitleFriendsEnabled)
		if not ok or IsSecret(enabled) or enabled ~= false then
			return false
		end
	end
	local ok, enabled = pcall(BFL.CanUseWoWFriendList)
	return ok and not IsSecret(enabled) and enabled == true
end

function GlobalSync:IsEnabled()
	return BetterFriendlistDB and BetterFriendlistDB.enableGlobalSync == true and self:IsAvailable()
end

function GlobalSync:CanPropagateRemoval()
	return self:IsEnabled() and BetterFriendlistDB.enableGlobalSyncDeletion == true
end

function GlobalSync:IsLegacyRecord(entry)
	-- Keep data written by earlier Title Friend support out of legacy sync.
	return IsReadableTable(entry) and entry.titleFaction == nil and entry.ruleset == nil
end

local function GetStoredFriend(faction, key)
	local database = BetterFriendlistDB and BetterFriendlistDB.GlobalFriends
	local friends = database and database[faction]
	local entry = friends and friends[key]
	return GlobalSync:IsLegacyRecord(entry) and entry or nil
end

local function CanChangeFriends()
	if BFL.IsActionRestricted and BFL:IsActionRestricted() then
		return false
	end
	if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
		local ok, restricted = pcall(C_ChatInfo.InChatMessagingLockdown)
		return ok and not IsSecret(restricted) and restricted == false
	end
	return true
end

local function TryFriendAction(action, ...)
	if not GlobalSync:IsEnabled() or not CanChangeFriends()
		or (action == BFL.RemoveFriend and not GlobalSync:CanPropagateRemoval()) then
		return false
	end
	local ok, dispatched = pcall(action, ...)
	return ok and not IsSecret(dispatched) and dispatched == true
end

local function AddStoredFriend(name, key)
	local recent = BFL:GetModule("RecentlyAdded")
	if recent and recent.IgnoreSyncedFriend then recent:IgnoreSyncedFriend(name, key, ADD_RETRY_DELAY) end
	return BFL.AddFriend(name)
end

function GlobalSync:RestoreStoredFriend(faction, key, expected)
	local entry = GetStoredFriend(faction, key)
	if not self:IsEnabled() or not entry or (expected and entry ~= expected) or not self:ShouldAddFriend(key) then
		return false
	end
	if TryFriendAction(AddStoredFriend, key, key) then
		self.pendingRestores = self.pendingRestores or {}
		self.pendingRestores[entry] = true
		self:OnFriendListUpdate()
		return true
	end
	return false
end

local function FindLocalFriend(sync, key, entry)
	local count = GetFriendCount()
	local realm = GetNormalizedRealmName()
	local hasGUID = IsName(entry.guid)
	for index = 1, count or 0 do
		local info = GetReadableFriend(index)
		if info and ((hasGUID and IsName(info.guid) and info.guid == entry.guid)
			or (not hasGUID and MatchesName(sync:GetFriendKey(info.name, realm), key)))
		then
			return info.name, IsName(info.guid) and info.guid or nil
		end
	end
end

-- Capture both the record and the resolved local target for confirmation.
-- A stale dialog must never remove a different contact after a sync or import.
function GlobalSync:PlanRemoval(faction, key)
	local entry = GetStoredFriend(faction, key)
	if not entry or entry.deleted or not self:IsEnabled() then return end
	local propagate = self:CanPropagateRemoval()
	local name, guid
	if propagate then name, guid = FindLocalFriend(self, key, entry) end
	return {
		entry = entry, generation = self.storageGeneration, propagate = propagate,
		name = name, guid = guid,
	}
end

function GlobalSync:DeleteStoredFriend(faction, key, plan)
	local current = self:PlanRemoval(faction, key)
	if not current or not plan or current.entry ~= plan.entry or current.generation ~= plan.generation
		or current.propagate ~= plan.propagate or current.name ~= plan.name or current.guid ~= plan.guid then return false end
	if current.name and not TryFriendAction(BFL.RemoveFriend, current.name) then return false end
	local entry = current.entry
	entry.deleted, entry.deletedTime = true, time()
	-- A storage-only removal cannot become a live deletion when the option changes.
	entry.storedOnly = not current.propagate or nil
	return true
end

function GlobalSync:GetStoredEntryCount()
	local database = BetterFriendlistDB and BetterFriendlistDB.GlobalFriends
	if not IsReadableTable(database) then return 0 end
	local count = 0
	for _, friends in pairs(database) do
		if IsReadableTable(friends) then
			for _, entry in pairs(friends) do
				if self:IsLegacyRecord(entry) then count = count + 1 end
			end
		end
	end
	return count
end

local function ClearLocalTable(value)
	if not IsReadableTable(value) then return end
	for key in pairs(value) do value[key] = nil end
end

function GlobalSync:CancelSync()
	self.storageGeneration = (self.storageGeneration or 0) + 1
	if self.addQueueTicker then self.addQueueTicker:Cancel(); self.addQueueTicker = nil end
	if self.updateTimer then self.updateTimer:Cancel(); self.updateTimer = nil end
	self.processingQueue, self.syncDeferred = false, false
	self.deletionSnapshot, self.pendingIndexRemoval, self.refreshDatabase = nil, nil, nil
	ClearLocalTable(self.pendingRestores)
	ClearLocalTable(self.attemptedAdds)
end

-- Clear the legacy database independently of the live friends list.
function GlobalSync:ClearStoredEntries()
	if not self:IsAvailable() then return 0 end
	self:CancelSync()
	local database = BetterFriendlistDB and BetterFriendlistDB.GlobalFriends
	if not IsReadableTable(database) then return 0 end
	local count = self:GetStoredEntryCount()
	for _, friends in pairs(database) do
		if IsReadableTable(friends) then
			for key, entry in pairs(friends) do
				if self:IsLegacyRecord(entry) then
					friends[key] = nil
				end
			end
		end
	end
	return count
end

function GlobalSync:SetStoredFriendNote(faction, key, note, expected)
	local entry = GetStoredFriend(faction, key)
	if not self:IsAvailable() or not entry or (expected and entry ~= expected) or IsSecret(note) or type(note) ~= "string" then
		return
	end
	entry.notes = note
	if not self:IsEnabled() then return end
	local name = FindLocalFriend(self, key, entry)
	if name then
		TryFriendAction(BFL.SetFriendNotes, name, note)
	end
	return true
end

-- Helper: Get Normalized Realm Name (for DB keys and internal matching)
local function GetNormalizedRealm()
	return GetNormalizedRealmName()
end

-- Helper: Get Display Realm Name (for AddFriend API - preserves spaces/hyphens)
local function GetDisplayRealmName()
	return _G.GetRealmName()
end

-- Helper: Determine whether a FriendUID should be added (self-check)
function GlobalSync:ShouldAddFriend(friendUID, currentRealm, currentPlayerName)
	if not IsName(friendUID) then
		return false
	end

	currentRealm = currentRealm or GetNormalizedRealm()
	if currentPlayerName == nil then
		local getName = HasRegionalNames() and UnitNameUnmodified or UnitName
		local name, suffix = getName("player")
		if HasRegionalNames() and BFL.GetCopyCharacterName then
			currentPlayerName = BFL.GetCopyCharacterName(name, nil, suffix)
		else
			currentPlayerName = name
		end
	end
	if not IsName(currentPlayerName) then
		return false
	end
	if HasRegionalNames() then
		return friendUID:lower() ~= currentPlayerName:lower()
	end
	if not IsName(currentRealm) then
		return false
	end

	local name, realm = self:GetFriendNameAndRealm(friendUID)
	if not name or not realm then
		return false
	end

	local isSelf = (name == currentPlayerName) and (string.gsub(realm, "%s+", "") == currentRealm)
	return not isSelf
end

function GlobalSync:Initialize()
	if BFL.IsMainline then
		local function RefreshAvailability()
			self:RefreshAvailability()
		end
		BFL:RegisterEventCallback("LEGACY_FRIEND_SYSTEM_STATUS_UPDATED", RefreshAvailability)
		BFL:RegisterEventCallback("GAME_RULES_CHANGED", RefreshAvailability)
	end
	self:RefreshAvailability()
end

function GlobalSync:OnPlayerLogin()
	self:RefreshAvailability()
end

function GlobalSync:RefreshAvailability()
	local available = self:IsAvailable()
	local previous = self.available
	if previous == available then return end
	self.available = available
	if available then
		self:StartLegacySync()
		self:OnFriendListUpdate()
	elseif self.eventGate then
		self.eventGate.active = false
		self:CancelSync()
	end
	if previous ~= nil then
		local Settings = BFL:GetModule("Settings")
		if Settings and Settings.RefreshGlobalSyncAvailability then
			Settings:RefreshGlobalSyncAvailability()
		end
	end
end

function GlobalSync:StartLegacySync()
	-- Initialize DB structure if missing
	if not BetterFriendlistDB.GlobalFriends then
		BetterFriendlistDB.GlobalFriends = {
			Alliance = {},
			Horde = {},
		}
	end

	-- Perform Migration to Flat Structure
	self:MigrateGlobalFriends()

	-- Hook Deletion APIs
	self:HookDeletionAPIs()

	if self.eventGate then
		self.eventGate.active = true
	else
		self.eventGate = { active = true }
		self:RegisterEvents()
	end

	-- Initialize session tracking for attempted adds
	self.attemptedAdds = {}

	-- Ensure current realm display name is in the reverse lookup
	local normalizedRealm = GetNormalizedRealm()
	if BFL.RealmDisplayNames and normalizedRealm then
		BFL.RealmDisplayNames[normalizedRealm] = GetDisplayRealmName()
	end

	-- Request friend list update from server to ensure we have data
	if BFL.ShowFriends then
		BFL.ShowFriends()
	end

	-- BFL:DebugPrint("GlobalSync Module Initialized")
end

function GlobalSync:MigrateGlobalFriends()
	if BetterFriendlistDB.globalFriendsMigrated then
		return
	end

	-- BFL:DebugPrint("GlobalSync: Starting migration to flat structure...")

	local newStructure = {
		Alliance = {},
		Horde = {},
	}

	local count = 0

	-- Iterate old structure: [Faction][StorageKey][Name]
	for faction, storageKeys in pairs(BetterFriendlistDB.GlobalFriends) do
		if newStructure[faction] then
			for storageKey, friends in pairs(storageKeys) do
				-- Extract Realm from StorageKey (Format: "Realm - CharacterName" or legacy "Realm")
				local realm = string.match(storageKey, "^(.+) %- .+$") or storageKey

				for name, data in pairs(friends) do
					local friendUID = self:GetFriendKey(name, realm)

					-- Store in new structure (overwrite duplicates, last one wins)
					newStructure[faction][friendUID] = {
						notes = data.notes,
						guid = data.guid,
						lastSeen = data.lastSeen or time(), -- Preserve or add timestamp
					}
					count = count + 1
				end
			end
		end
	end

	-- Replace old DB with new structure
	BetterFriendlistDB.GlobalFriends = newStructure
	BetterFriendlistDB.globalFriendsMigrated = true

	-- BFL:DebugPrint("GlobalSync: Migration complete. Migrated " .. count .. " friends.")
end

function GlobalSync:HookDeletionAPIs()
	if self.hooksInstalled then
		return
	end
	self.hooksInstalled = true

	-- Hook RemoveFriend (Checks both Modern C_FriendList and Legacy Global)
	if C_FriendList and C_FriendList.RemoveFriend then
		hooksecurefunc(C_FriendList, "RemoveFriend", function(name)
			self:OnFriendRemoved(name)
		end)
	elseif RemoveFriend then
		hooksecurefunc("RemoveFriend", function(name)
			self:OnFriendRemoved(name)
		end)
	end

	-- An index may refer to a different row after the call. Reconcile a complete
	-- snapshot after the explicit removal instead of replacing Blizzard's API.
	if C_FriendList and C_FriendList.RemoveFriendByIndex then
		hooksecurefunc(C_FriendList, "RemoveFriendByIndex", function(index)
			if self:CanPropagateRemoval()
				and not IsSecret(index) and type(index) == "number" and CanChangeFriends() and self.deletionSnapshot
			then
				local pending = self.pendingIndexRemoval
				if pending and pending.snapshot == self.deletionSnapshot and time() <= pending.expires then
					pending.count = pending.count + 1
				else
					self.pendingIndexRemoval = { snapshot = self.deletionSnapshot, count = 1, expires = time() + 8 }
				end
				self:OnFriendListUpdate()
			end
		end)
	end

	-- Hook AddFriend
	if C_FriendList and C_FriendList.AddFriend then
		hooksecurefunc(C_FriendList, "AddFriend", function(name)
			self:OnFriendAdded(name)
		end)
	elseif AddFriend then
		hooksecurefunc("AddFriend", function(name)
			self:OnFriendAdded(name)
		end)
	end

	-- Hook SetFriendNotes
	if C_FriendList and C_FriendList.SetFriendNotes then
		hooksecurefunc(C_FriendList, "SetFriendNotes", function(name, notes)
			self:OnFriendNoteUpdated(name, notes)
		end)
	elseif SetFriendNotes then
		hooksecurefunc("SetFriendNotes", function(name, notes)
			self:OnFriendNoteUpdated(name, notes)
		end)
	end

	-- BFL:DebugPrint("GlobalSync: Deletion APIs hooked.")
end

function GlobalSync:OnFriendNoteUpdated(name, notes)
	if not IsName(name) or IsSecret(notes) or (notes ~= nil and type(notes) ~= "string")
		or not self:IsEnabled()
	then
		return
	end

	local faction = GetFaction()
	local realm = GetNormalizedRealm()

	if not IsName(faction) or not IsName(realm) then
		return
	end

	local friendUID = self:GetFriendKey(name, realm)
	if not friendUID then
		return
	end

	-- Update DB if entry exists
	local entry = GetStoredFriend(faction, friendUID)
	if entry then
		entry.notes = notes
		-- BFL:DebugPrint("GlobalSync: Updated DB note for " .. friendUID .. " (Hooked SetFriendNotes).")
	end
end

function GlobalSync:OnFriendAdded(name)
	if not IsName(name) or not self:IsEnabled() or not CanChangeFriends() then
		return
	end

	local faction = GetFaction()
	local realm = GetNormalizedRealm()

	if not IsName(faction) or not IsName(realm) then
		return
	end

	local friendUID = self:GetFriendKey(name, realm)
	if not friendUID then
		return
	end

	local entry = GetStoredFriend(faction, friendUID)
	if entry and entry.deleted then
		self.pendingRestores = self.pendingRestores or {}
		self.pendingRestores[entry] = true
	end
end

function GlobalSync:OnFriendRemoved(name)
	if not self:CanPropagateRemoval() or not CanChangeFriends() then
		return
	end
	if not IsName(name) then
		return
	end

	local faction = GetFaction()
	local realm = GetNormalizedRealm()

	if not IsName(faction) or not IsName(realm) then
		return
	end

	local friendUID = self:GetFriendKey(name, realm)
	if not friendUID then
		return
	end

	-- Check if exists in DB
	local entry = GetStoredFriend(faction, friendUID)
	if entry then
		-- Mark as deleted instead of removing
		entry.deleted = true
		entry.storedOnly = nil
		entry.deletedTime = time()
		-- BFL:DebugPrint("GlobalSync: Marked " .. friendUID .. " as DELETED in Global DB.")

		self.refreshDatabase = true
		self:OnFriendListUpdate()
	end
end

function GlobalSync:RegisterEvents()
	BFL:RegisterEventCallback("FRIENDLIST_UPDATE", function()
		self:OnFriendListUpdate()
	end, nil, self.eventGate)
	BFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", function()
		if self.syncDeferred then
			self:OnFriendListUpdate()
		end
	end, nil, self.eventGate)
end

function GlobalSync:OnFriendListUpdate()
	if not self:IsEnabled() then
		return
	end
	-- Throttle updates
	if self.updateTimer then
		return
	end
	local generation = self.storageGeneration or 0
	self.updateTimer = C_Timer.NewTimer(2, function()
		if generation ~= (self.storageGeneration or 0) then return end
		self:PerformSync()
		if generation == (self.storageGeneration or 0) then self.updateTimer = nil end
	end)
end

function GlobalSync:ReconcileIndexRemoval(realm)
	if not self:CanPropagateRemoval() then
		self.deletionSnapshot, self.pendingIndexRemoval = nil, nil
		return
	end
	local count = GetFriendCount()
	if not count then
		return
	end
	local names = {}
	for i = 1, count do
		local info = GetReadableFriend(i)
		if not info then
			return
		end
		names[self:GetFriendKey(info.name, realm)] = info.name
	end
	local pending = self.pendingIndexRemoval
	self.deletionSnapshot = { names = names, count = count }
	if not pending then
		return
	end
	if time() > pending.expires then
		self.pendingIndexRemoval = nil
		return
	end
	if count == pending.snapshot.count then
		return
	end
	self.pendingIndexRemoval = nil
	if count ~= pending.snapshot.count - pending.count then
		return
	end
	for key in pairs(names) do
		if not pending.snapshot.names[key] then
			return
		end
	end
	for key, name in pairs(pending.snapshot.names) do
		if not names[key] then
			self:OnFriendRemoved(name)
		end
	end
end

function GlobalSync:PerformSync()
	if not self:IsEnabled() then
		return
	end
	if self.processingQueue then
		return
	end
	self.syncDeferred = not CanChangeFriends()
	if self.syncDeferred then
		return
	end

	local faction = GetFaction()
	local realm = GetNormalizedRealm()

	if not IsName(faction) or not IsName(realm) then
		return
	end

	self:ReconcileIndexRemoval(realm)
	self:ExportFriends(faction, realm)
	self:ImportFriends(faction, realm)
	self:SyncDeletions(faction, realm)
	if self.refreshDatabase then
		self.refreshDatabase = nil
		local Settings = BFL:GetModule("Settings")
		if Settings and Settings.RefreshGlobalSyncTab then
			Settings:RefreshGlobalSyncTab()
		end
	end
end

function GlobalSync:ExportFriends(faction, realm)
	if not self:IsEnabled() then return end
	local numFriends = GetFriendCount()
	if not numFriends then
		return
	end

	-- Ensure faction table exists
	if not BetterFriendlistDB.GlobalFriends[faction] then
		BetterFriendlistDB.GlobalFriends[faction] = {}
	end

	local count = 0
	for i = 1, numFriends do
		local info = GetReadableFriend(i)
		local friendUID = info and self:GetFriendKey(info.name, realm)
		local dbEntry = friendUID and BetterFriendlistDB.GlobalFriends[faction][friendUID]
		local guid = info and IsName(info.guid) and info.guid or nil
		-- Never carry an old note, restore or deletion across a reused name.
		-- If the stored GUID cannot be checked yet, wait for a readable row.
		if dbEntry and not self:IsLegacyRecord(dbEntry) then
			friendUID = nil
		elseif dbEntry and IsName(dbEntry.guid) then
			if not guid then
				friendUID = nil
			elseif dbEntry.guid ~= guid then
				if self.pendingRestores then self.pendingRestores[dbEntry] = nil end
				dbEntry = nil
			end
		end
		if friendUID then
			local restored = dbEntry and self.pendingRestores and self.pendingRestores[dbEntry]
			if restored then
				self.pendingRestores[dbEntry] = nil
				dbEntry.deleted = nil
				dbEntry.deletedTime = nil
				dbEntry.storedOnly = nil
				dbEntry.restoring = true
			end
			local isDeleted = dbEntry and dbEntry.deleted
			local isRestoring = dbEntry and dbEntry.restoring

			local noteReadable = not IsSecret(info.notes) and (info.notes == nil or type(info.notes) == "string")
			local noteToSave = noteReadable and (info.notes or "") or (dbEntry and dbEntry.notes)
			local dbNote = dbEntry and dbEntry.notes

			-- SYNC NOTE LOGIC:
			-- 1. Restore: If restoring, force DB note.
			-- 2. DB Priority: If DB has a note, it overrides local note (DB is source of truth).
			-- 3. Local Priority: If DB has NO note, local note is saved to DB.

			if isRestoring then
				if dbNote and dbNote ~= "" then
					TryFriendAction(BFL.SetFriendNotes, info.name, dbNote)
					noteToSave = dbNote
					-- BFL:DebugPrint("GlobalSync: Restored note for " .. info.name)
				end
				BetterFriendlistDB.GlobalFriends[faction][friendUID].restoring = nil
			elseif not isDeleted and dbNote and noteReadable then
				-- DB has a note. Check if we need to enforce it.
				if noteToSave ~= dbNote then
					TryFriendAction(BFL.SetFriendNotes, info.name, dbNote)
					noteToSave = dbNote
					-- BFL:DebugPrint("GlobalSync: Enforced DB note for " .. info.name)
				end
			end

			-- Only update if NOT marked as deleted (unless we want to force un-delete, but AddFriend hook handles that)
			if not isDeleted then
				-- Open rows and confirmation plans refer to this table. Keep it only
				-- for the same identity, replacing it if the character changed.
				local entry = dbEntry and dbEntry.guid == guid and dbEntry or {}
				entry.notes, entry.guid, entry.lastSeen = noteToSave, guid, time()
				BetterFriendlistDB.GlobalFriends[faction][friendUID] = entry
				count = count + 1
			end
		end
	end

	-- BFL:DebugPrint("GlobalSync: Exported " .. count .. " friends to flat DB.")
end

-- The roster can change between planning and each delayed batch. Read it
-- once per batch, using the same identity checks as the initial plan.
local function ReadAddRoster(sync, currentRealm)
	if not IsName(currentRealm) then return end
	local numFriends = GetFriendCount()
	if not numFriends or numFriends >= 100 then return end
	local roster = { keys = {}, names = {}, guids = {}, guidsComplete = true, remaining = 100 - numFriends }

	-- Build connected realm set for current realm (normalized names)
	local connectedRealms = { [currentRealm] = true }
	roster.connectedRealms = connectedRealms
	local connectedList = BFL.GetConnectedRealms and BFL:GetConnectedRealms(currentRealm)
	if connectedList then
		for _, connRealm in ipairs(connectedList) do
			connectedRealms[connRealm] = true
		end
	end
	for i = 1, numFriends do
		local info = GetReadableFriend(i)
		if not info then return end
		local uid = sync:GetFriendKey(info.name, currentRealm)
		roster.keys[uid:lower()] = true
		if IsName(info.guid) then roster.guids[info.guid] = true else roster.guidsComplete = false end
		local name = sync:GetFriendNameAndRealm(uid)
		if name then roster.names[name:lower()] = true end
	end
	return roster
end

local function MissingFriend(sync, roster, key, data)
	if roster.keys[key:lower()] then return end
	if IsName(data.guid) and (not roster.guidsComplete or roster.guids[data.guid]) then return end
	local name, realm = sync:GetFriendNameAndRealm(key)
	if not name or (roster.connectedRealms[realm] and roster.names[name:lower()]) then return end
	return name, realm
end

function GlobalSync:ImportFriends(faction, currentRealm)
	if not self:IsEnabled() or not CanChangeFriends() or not BetterFriendlistDB.GlobalFriends[faction] then return end
	local roster = ReadAddRoster(self, currentRealm)
	if not roster then return end
	local friendsToAdd = {}
	-- Iterate FLAT structure: [Faction][FriendUID]
	local now = time()
	for friendUID, data in pairs(BetterFriendlistDB.GlobalFriends[faction]) do
		local attempt = self.attemptedAdds[friendUID]
		if self:IsLegacyRecord(data) and not data.deleted and (not attempt or (attempt.count < MAX_ADD_DISPATCHES and now >= attempt.retryAt)) then
			local name, realm = MissingFriend(self, roster, friendUID, data)
			if name and self:ShouldAddFriend(friendUID, currentRealm) then
				if realm and not roster.connectedRealms[realm] then
					local displayRealm = BFL.RealmDisplayNames and BFL.RealmDisplayNames[realm] or realm
					name = name .. "-" .. displayRealm
				end
				table.insert(friendsToAdd, { key = friendUID, name = name, faction = faction })
				if #friendsToAdd >= roster.remaining then break end
			end
		end
	end

	-- Process queue
	if #friendsToAdd > 0 then
		-- BFL:DebugPrint("GlobalSync: Found " .. #friendsToAdd .. " missing friends.")
		self:ProcessAddQueue(friendsToAdd)
	end
end

function GlobalSync:SyncDeletions(faction, currentRealm)
	-- Check if deletion sync is enabled
	if not self:CanPropagateRemoval() then
		return
	end
	if not BetterFriendlistDB.GlobalFriends[faction] then
		return
	end

	local friendsToRemove = {}

	-- Iterate current friends
	local numFriends = GetFriendCount()
	if not numFriends then
		return
	end
	for i = 1, numFriends do
		local info = GetReadableFriend(i)
		if info then
			local friendUID = self:GetFriendKey(info.name, currentRealm)

			-- Check if marked as deleted in DB
			local dbEntry = GetStoredFriend(faction, friendUID)
			if dbEntry and dbEntry.deleted and not dbEntry.storedOnly
				and (not IsName(dbEntry.guid) or (IsName(info.guid) and info.guid == dbEntry.guid)) then
				table.insert(friendsToRemove, info.name)
			end
		end
	end

	-- Process removals
	if #friendsToRemove > 0 then
		-- BFL:DebugPrint("GlobalSync: Found " .. #friendsToRemove .. " friends marked for deletion.")
		for _, name in ipairs(friendsToRemove) do
			-- BFL:DebugPrint("GlobalSync: Removing " .. name .. " (Synced Deletion)")
			TryFriendAction(BFL.RemoveFriend, name)
		end
	end
end

function GlobalSync:ProcessAddQueue(queue)
	if not self:IsEnabled() or self.processingQueue then
		return
	end
	self.processingQueue = true

	local index = 1
	local max = #queue
	for _, entry in ipairs(queue) do
		entry.record = GetStoredFriend(entry.faction, entry.key)
	end

	if self.addQueueTicker then
		self.addQueueTicker:Cancel()
		self.addQueueTicker = nil
	end

	local generation = self.storageGeneration or 0
	self.addQueueTicker = C_Timer.NewTicker(0.5, function(timer)
		if generation ~= (self.storageGeneration or 0) then timer:Cancel(); return end
		local legacyMode = self:IsAvailable()
		if not BetterFriendlistDB.enableGlobalSync or not legacyMode or not CanChangeFriends() then
			self.syncDeferred = BetterFriendlistDB.enableGlobalSync and legacyMode
			timer:Cancel()
			self.addQueueTicker = nil
			self.processingQueue = false
			return
		end

		local roster = index <= max and ReadAddRoster(self, GetNormalizedRealm())
		for i = 1, BATCH_SIZE do
			if index > max or not roster or roster.remaining <= 0 then
				timer:Cancel()
				self.addQueueTicker = nil
				self.processingQueue = false
				-- BFL:DebugPrint("GlobalSync: Finished syncing friends.")
				return
			end

			local entry = queue[index]
			local stored = GetStoredFriend(entry.faction, entry.key)
			if stored and stored == entry.record and not stored.deleted and MissingFriend(self, roster, entry.key, stored)
				and TryFriendAction(AddStoredFriend, entry.name, entry.key) then
				roster.remaining = roster.remaining - 1
				-- AddFriend has no server acknowledgement. A later update may retry
				-- a still-missing friend after the cooldown, with a per-session cap.
				local attempt = self.attemptedAdds[entry.key]
				self.attemptedAdds[entry.key] = {
					count = (attempt and attempt.count or 0) + 1,
					retryAt = time() + ADD_RETRY_DELAY,
				}
			end

			index = index + 1
		end
	end)
end

-- Register module
BFL.Modules[MODULE_NAME] = GlobalSync
