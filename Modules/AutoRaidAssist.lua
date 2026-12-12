-- Modules/AutoRaidAssist.lua
-- Automatically promotes configured raid members to raid assistant.

local ADDON_NAME, BFL = ...

local AutoRaidAssist = BFL:RegisterModule("AutoRaidAssist", {})
AutoRaidAssist.friendStatusEventGate = AutoRaidAssist.friendStatusEventGate or { active = false }

local AUTO_RAID_ASSIST_VERSION = 1
local PROMOTION_COOLDOWN = 2.5
local PROMOTION_QUEUE_DELAY = 0.75
local PROMOTION_RETRY_GRACE = 0.25
local PROMOTION_MAX_ATTEMPTS = 3
local PROMOTION_ATTEMPT_RESET = 30
local EVALUATE_DELAY = 0.35
local GUILD_ROSTER_REFRESH_INTERVAL = 30
local MAX_SUGGESTIONS = 5
local MAX_TARGET_ROWS = 12
local SUGGESTION_ROW_HEIGHT = 40
local TARGET_ROW_HEIGHT = 40
local ROSTER_SETTLE_DELAYS = { 1.0, 2.5 }
local CANDIDATE_SOURCE_PRIORITY = {
	bnetFriend = 1,
	wowFriend = 2,
	titleFriend = 2,
	guild = 3,
	group = 4,
}

local function GetContactIdentity()
	return BFL and BFL.GetModule and BFL:GetModule("ContactIdentity")
end

local function GetFriendsList()
	return BFL and BFL.GetModule and BFL:GetModule("FriendsList")
end

local function GetDB()
	return BFL and BFL.GetModule and BFL:GetModule("DB")
end

local function IsSecret(value)
	return BFL.IsSecret and BFL:IsSecret(value)
end

local function IsReadableTable(value)
	return not IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local function ReadBoolean(api, ...)
	if type(api) ~= "function" then return nil end
	local ok, value = pcall(api, ...)
	if not ok or IsSecret(value) or type(value) ~= "boolean" then return nil end
	return value
end

local function HasReadableUnit(unit)
	return not UnitExists or ReadBoolean(UnitExists, unit) == true
end

local function UsesRegionalNames()
	return BFL.AreRegionalUniqueNamesEnabled and BFL.AreRegionalUniqueNamesEnabled() == true
end

local function CurrentRealm()
	if UsesRegionalNames() or not GetNormalizedRealmName then
		return nil
	end
	local realm = GetNormalizedRealmName()
	return not IsSecret(realm) and type(realm) == "string" and realm or nil
end

local function CanonicalContactKey(identity, key)
	local kind, value = identity:SplitContactKey(key)
	if kind == "player" and UsesRegionalNames() then
		return identity:GetContactKeyFromPlayerName(value)
	end
	return kind and key or nil
end

local function IsTitleFriendRow(friend)
	return IsReadableTable(friend) and BFL.IsTitleFriend
		and (BFL.IsTitleFriend(friend) or (IsReadableTable(friend.accountInfo) and BFL.IsTitleFriend(friend.accountInfo)))
end

local function GetTitleCharacterName(identity, friend)
	if not IsTitleFriendRow(friend) then return nil end
	local game = IsReadableTable(friend.gameAccountInfo) and friend.gameAccountInfo or nil
	local project = game and game.wowProjectID
	if IsSecret(project) or (project ~= nil and WOW_PROJECT_ID and project ~= WOW_PROJECT_ID) then return nil end
	local name = identity:FirstCleanString(game and game.characterName, friend.characterName)
	local realm
	if not UsesRegionalNames() then
		realm = identity:FirstCleanString(game and game.realmName, friend.realmName)
		-- A Title row is not necessarily on the player's realm. Missing target
		-- realm information cannot authorize a same-named character at home.
		if not name or (not realm and not name:find("-", 1, true)) then return nil end
	end
	name = identity:NormalizePlayerName(name, realm)
	if name and name:match("^[^%s%-]+[%s%-]+[^%s%-]+$") then return name end
	return nil
end

local function ResolveFriendContactKey(identity, friend)
	if not IsReadableTable(friend) then return nil end
	if IsTitleFriendRow(friend) then
		-- Persist the selected character, never a numeric Title account ID whose
		-- cross-session identity is not established by the API contract.
		return identity:GetContactKeyFromPlayerName(GetTitleCharacterName(identity, friend))
	end
	return identity:ResolveContactKeyFromFriend(friend)
end

local function SafeTime()
	if GetTime then
		return GetTime()
	end
	if time then
		return time()
	end
	return 0
end

local function IsDebugLogEnabled()
	return BFL and BFL.DebugPrint and BFL.debugPrintEnabled == true
end

local function DebugValue(value)
	if not IsDebugLogEnabled() then
		return nil
	end
	if IsSecret(value) then
		return "<restricted>"
	end
	if value == nil then
		return "<nil>"
	end
	if value == true then
		return "true"
	end
	if value == false then
		return "false"
	end
	return tostring(value)
end

local function CountTableKeys(tableValue)
	local count = 0
	if type(tableValue) == "table" then
		for _ in pairs(tableValue) do
			count = count + 1
		end
	end
	return count
end

local function DebugLog(message, ...)
	if not IsDebugLogEnabled() then
		return
	end
	if select("#", ...) > 0 then
		local ok, formatted = pcall(string.format, tostring(message), ...)
		if ok then
			message = formatted
		end
	end
	BFL:DebugPrint("|cff00bfff[BFL Auto Assist]|r " .. tostring(message or ""))
end

local function GetBFLActionRestrictedState()
	if not (BFL and BFL.IsActionRestricted) then
		return nil
	end
	local ok, result = pcall(BFL.IsActionRestricted, BFL)
	if not ok then return "error" end
	if IsSecret(result) then return true end
	return result == true
end

local function IsPromotionActionRestricted()
	return InCombatLockdown and InCombatLockdown() == true
end

local function IsActiveRaidContext()
	return ReadBoolean(IsInRaid) == true
end

local function IsWoWGameAccount(gameAccountInfo)
	if not IsReadableTable(gameAccountInfo) then
		return false
	end
	if IsSecret(gameAccountInfo.isOnline) or IsSecret(gameAccountInfo.clientProgram)
		or IsSecret(gameAccountInfo.wowProjectID) then
		return false
	end
	if gameAccountInfo.isOnline == false then
		return false
	end
	local client = gameAccountInfo.clientProgram
	if client and client ~= BNET_CLIENT_WOW and client ~= "WoW" then
		return false
	end
	if gameAccountInfo.wowProjectID and WOW_PROJECT_ID and gameAccountInfo.wowProjectID ~= WOW_PROJECT_ID then
		return false
	end
	return true
end

local function GetFriendCandidateSource(friend, kind)
	if IsTitleFriendRow(friend) then
		return "titleFriend"
	end
	if kind == "bnet" then
		return "bnetFriend"
	end
	return "wowFriend"
end

local function TryHookTableFunction(owner, methodName, callback)
	if not (hooksecurefunc and type(owner) == "table" and type(owner[methodName]) == "function") then
		return false
	end
	local ok = pcall(hooksecurefunc, owner, methodName, callback)
	return ok == true
end

local function TryHookGlobalFunction(functionName, callback)
	if not (hooksecurefunc and type(functionName) == "string" and type(_G[functionName]) == "function") then
		return false
	end
	local ok = pcall(hooksecurefunc, functionName, callback)
	return ok == true
end

local function NotifySettingsChanged()
	if BFL then
		BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
	end
end

function AutoRaidAssist:NormalizeDB()
	if type(BetterFriendlistDB) ~= "table" then
		return nil
	end
	if type(BetterFriendlistDB.autoRaidAssist) ~= "table" then
		BetterFriendlistDB.autoRaidAssist = {}
	end

	local db = BetterFriendlistDB.autoRaidAssist
	if db.version == nil then
		db.version = AUTO_RAID_ASSIST_VERSION
	end
	if db.enabled == nil then
		db.enabled = false
	end
	if type(db.targets) ~= "table" then
		db.targets = {}
	end

	local ContactIdentity = GetContactIdentity()
	if ContactIdentity then
		local seen = {}
		local normalizedTargets = {}
		for _, target in ipairs(db.targets) do
			if type(target) == "table" then
				local key = CanonicalContactKey(ContactIdentity, target.key or target.id)
				local kind, value = ContactIdentity:SplitContactKey(key)
				local lookupKey = ContactIdentity:NormalizeLookupKey(key)
				if kind and value and lookupKey and not seen[lookupKey] then
					seen[lookupKey] = true
					target.key = key
					target.id = key
					target.kind = kind
					target.value = value
					target.source = target.source or (kind == "bnet" and "bnetFriend" or "manual")
					normalizedTargets[#normalizedTargets + 1] = target
				end
			end
		end
		db.targets = normalizedTargets
	end

	self.normalizedDB = db
	self.dbCacheDirty = false
	return db
end

function AutoRaidAssist:Initialize()
	self.lastPromotionAttempt = {}
	self.promotionAttemptCounts = {}
	self.promotionQueue = {}
	self.promotionQueueLookup = {}
	self.promotionRetryTimers = {}
	self.candidateCache = nil
	self.normalizedDB = nil
	self.dbCacheDirty = true
	self.raidContextActive = IsActiveRaidContext()
	self:GetDB()
	self.friendStatusEventGate.active = self.raidContextActive and self:GetEnabledSetting()
	DebugLog("Initialize enabled=%s targets=%d", DebugValue(self:IsEnabled()), self:GetTargetCount())
	self:RegisterEvents()
end

function AutoRaidAssist:OnPlayerLogin()
	DebugLog("PLAYER_LOGIN scheduling initial evaluation")
	self:ScheduleEvaluate("login", 1)
end

function AutoRaidAssist:RegisterEvents()
	if self.eventsRegistered then
		DebugLog("RegisterEvents skipped; events already registered")
		return
	end
	self.eventsRegistered = true
	DebugLog("RegisterEvents installing callbacks")

	local function Schedule(reason)
		-- Friend status events can fire in large bursts while solo. Auto Assist has
		-- no work to do until a raid exists, so reject them before cache invalidation
		-- or timer allocation.
		if
			not AutoRaidAssist.raidContextActive
			or not IsActiveRaidContext()
			or not AutoRaidAssist:GetEnabledSetting()
		then
			return
		end
		AutoRaidAssist.raidContextActive = true
		AutoRaidAssist:InvalidateCandidateCache()
		DebugLog("Event trigger reason=%s -> ScheduleEvaluate", DebugValue(reason))
		AutoRaidAssist:ScheduleEvaluate(reason)
	end
	local function ScheduleRoster(reason)
		local inRaid = IsActiveRaidContext()
		if not inRaid then
			AutoRaidAssist.friendStatusEventGate.active = false
			if AutoRaidAssist.raidContextActive then
				AutoRaidAssist:DeactivateRaidContext(reason or "roster")
			end
			return
		end
		if not AutoRaidAssist:GetEnabledSetting() then
			AutoRaidAssist.friendStatusEventGate.active = false
			return
		end
		AutoRaidAssist.raidContextActive = true
		AutoRaidAssist.friendStatusEventGate.active = true
		AutoRaidAssist:InvalidateCandidateCache()
		DebugLog("Roster event trigger reason=%s -> ScheduleRosterEvaluate", DebugValue(reason))
		AutoRaidAssist:ScheduleRosterEvaluate(reason)
	end

	local rosterTriggerEvents = {
		{ "GROUP_ROSTER_UPDATE", "group" }, { "RAID_ROSTER_UPDATE", "raid" }, { "PARTY_LEADER_CHANGED", "leader" },
		{ "GROUP_FORMED", "group-formed" }, { "GROUP_JOINED", "group-joined" }, { "PLAYER_ENTERING_WORLD", "entering-world" },
		{ "UPDATE_INSTANCE_INFO", "instance-info" }, { "INSTANCE_GROUP_SIZE_CHANGED", "instance-size" }, { "PLAYER_DIFFICULTY_CHANGED", "difficulty" },
		{ "PLAYER_ROLES_ASSIGNED", "roles" }, { "PARTY_MEMBER_ENABLE", "party-member-enable" }, { "PARTY_MEMBER_DISABLE", "party-member-disable" },
	}

	for _, trigger in ipairs(rosterTriggerEvents) do
		local eventName = trigger[1]
		local reason = trigger[2]
		BFL:RegisterEventCallback(eventName, function()
			ScheduleRoster(reason)
		end, 70)
	end

	BFL:RegisterEventCallback("BN_FRIEND_INFO_CHANGED", function()
		Schedule("bnet")
	end, 80, self.friendStatusEventGate)
	BFL:RegisterEventCallback("BN_FRIEND_ACCOUNT_ONLINE", function()
		Schedule("bnet-online")
	end, 80, self.friendStatusEventGate)
	BFL:RegisterEventCallback("BN_FRIEND_ACCOUNT_OFFLINE", function()
		Schedule("bnet-offline")
	end, 80, self.friendStatusEventGate)
	BFL:RegisterEventCallback("FRIENDLIST_UPDATE", function()
		Schedule("friendlist")
	end, 80, self.friendStatusEventGate)
	BFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", function()
		if AutoRaidAssist.needsCombatRetry then
			AutoRaidAssist.needsCombatRetry = nil
			DebugLog("PLAYER_REGEN_ENABLED retrying after combat/restriction")
			Schedule("combat")
		else
			DebugLog("PLAYER_REGEN_ENABLED no pending combat retry")
		end
	end, 70)

	self:RegisterConversionHooks()
	self:RegisterDemotionHooks()
end

function AutoRaidAssist:DeactivateRaidContext(reason)
	self.raidContextActive = false
	self.friendStatusEventGate.active = false
	self.needsCombatRetry = nil
	if self.pendingTimer and self.pendingTimer.Cancel then
		self.pendingTimer:Cancel()
	end
	self.pendingTimer = nil
	self:CancelRosterRetryTimers()
	self:CancelPromotionRetryTimers()
	self:ClearPromotionQueue()
	self:ClearDemotedTargets(reason or "not-raid")
end

function AutoRaidAssist:RegisterConversionHooks()
	if self.conversionHooksRegistered then
		DebugLog("RegisterConversionHooks skipped; hooks already registered")
		return
	end
	self.conversionHooksRegistered = true

	local function ScheduleConversion()
		DebugLog("Convert-to-raid hook fired")
		AutoRaidAssist:ScheduleRosterEvaluate("convert-to-raid")
	end

	DebugLog("Hook BFL.ConvertToRaid installed=%s", DebugValue(TryHookTableFunction(BFL, "ConvertToRaid", ScheduleConversion)))

	if C_PartyInfo then
		DebugLog(
			"Hook C_PartyInfo.ConvertToRaid installed=%s",
			DebugValue(TryHookTableFunction(C_PartyInfo, "ConvertToRaid", ScheduleConversion))
		)
		DebugLog(
			"Hook C_PartyInfo.ConfirmConvertToRaid installed=%s",
			DebugValue(TryHookTableFunction(C_PartyInfo, "ConfirmConvertToRaid", ScheduleConversion))
		)
	else
		DebugLog("C_PartyInfo unavailable; skipping C_PartyInfo conversion hooks")
	end

	DebugLog("Hook global ConvertToRaid installed=%s", DebugValue(TryHookGlobalFunction("ConvertToRaid", ScheduleConversion)))
	DebugLog(
		"Hook global RaidFrame_ConvertToRaid installed=%s",
		DebugValue(TryHookGlobalFunction("RaidFrame_ConvertToRaid", ScheduleConversion))
	)
end

function AutoRaidAssist:RegisterDemotionHooks()
	if self.demotionHooksRegistered then
		DebugLog("RegisterDemotionHooks skipped; hooks already registered")
		return
	end
	self.demotionHooksRegistered = true

	local function RememberDemotion(nameOrUnit)
		AutoRaidAssist:RememberDemotedTarget(nameOrUnit)
	end

	if C_PartyInfo then
		DebugLog(
			"Hook C_PartyInfo.DemoteAssistant installed=%s",
			DebugValue(TryHookTableFunction(C_PartyInfo, "DemoteAssistant", RememberDemotion))
		)
	else
		DebugLog("C_PartyInfo unavailable; skipping C_PartyInfo demotion hook")
	end

	DebugLog("Hook global DemoteAssistant installed=%s", DebugValue(TryHookGlobalFunction("DemoteAssistant", RememberDemotion)))
end

function AutoRaidAssist:GetDB()
	local db = type(BetterFriendlistDB) == "table" and BetterFriendlistDB.autoRaidAssist or nil
	if
		not self.dbCacheDirty
		and self.normalizedDB == db
		and type(db) == "table"
		and db.version ~= nil
		and db.enabled ~= nil
		and type(db.targets) == "table"
	then
		return db
	end
	return self:NormalizeDB()
end

function AutoRaidAssist:GetEnabledSetting()
	local db = self:GetDB()
	return db ~= nil and db.enabled == true
end

function AutoRaidAssist:IsEnabled()
	return self:GetEnabledSetting()
end

function AutoRaidAssist:SetEnabled(enabled)
	local db = self:GetDB()
	if not db then
		DebugLog("SetEnabled(%s) failed: missingDB", DebugValue(enabled == true))
		return false
	end
	local newValue = enabled == true
	if db.enabled == newValue then
		DebugLog("SetEnabled(%s) skipped: already in requested state", DebugValue(newValue))
		return true
	end
	db.enabled = newValue
	local activeRaid = newValue and IsActiveRaidContext()
	if activeRaid then
		self.raidContextActive = true
	end
	self.friendStatusEventGate.active = activeRaid == true
	DebugLog("SetEnabled changed enabled=%s targets=%d", DebugValue(newValue), self:GetTargetCount())
	NotifySettingsChanged()
	self:InvalidateCandidateCache()
	if newValue then
		self:ScheduleEvaluate("enabled")
	else
		self:ClearPromotionQueue()
		self:CancelPromotionRetryTimers()
		self.promotionAttemptCounts = {}
		self:ClearDemotedTargets("disabled")
		self:CancelRosterRetryTimers()
		if self.pendingTimer and self.pendingTimer.Cancel then
			self.pendingTimer:Cancel()
		end
		self.pendingTimer = nil
		self.needsCombatRetry = nil
		DebugLog("SetEnabled disabled: pending timers and promotion queue cleared")
	end
	return true
end

function AutoRaidAssist:GetTargets()
	local db = self:GetDB()
	return db and db.targets or {}
end

function AutoRaidAssist:GetTargetCount()
	return #self:GetTargets()
end

function AutoRaidAssist:AddTarget(contactKey, source, displayName)
	local ContactIdentity = GetContactIdentity()
	if not ContactIdentity then
		DebugLog("AddTarget failed key=%s source=%s reason=missingIdentity", DebugValue(contactKey), DebugValue(source))
		return false, "missingIdentity"
	end
	contactKey = CanonicalContactKey(ContactIdentity, contactKey)
	local kind, value = ContactIdentity:SplitContactKey(contactKey)
	if not kind or not value then
		DebugLog("AddTarget failed key=%s source=%s reason=invalid", DebugValue(contactKey), DebugValue(source))
		return false, "invalid"
	end

	local db = self:GetDB()
	if not db then
		DebugLog("AddTarget failed key=%s source=%s reason=missingDB", DebugValue(contactKey), DebugValue(source))
		return false, "missingDB"
	end

	local lookupKey = ContactIdentity:NormalizeLookupKey(contactKey)
	for _, target in ipairs(db.targets) do
		if ContactIdentity:NormalizeLookupKey(target.key or target.id) == lookupKey then
			DebugLog("AddTarget skipped key=%s lookup=%s reason=duplicate", DebugValue(contactKey), DebugValue(lookupKey))
			return false, "duplicate"
		end
	end

	db.targets[#db.targets + 1] = {
		id = contactKey,
		key = contactKey,
		kind = kind,
		value = value,
		source = source or (kind == "bnet" and "bnetFriend" or "manual"),
		displayName = displayName,
		addedAt = time and time() or 0,
	}
	DebugLog(
		"AddTarget key=%s lookup=%s kind=%s source=%s display=%s totalTargets=%d",
		DebugValue(contactKey),
		DebugValue(lookupKey),
		DebugValue(kind),
		DebugValue(source),
		DebugValue(displayName),
		#db.targets
	)
	NotifySettingsChanged()
	self:InvalidateCandidateCache()
	self:ScheduleEvaluate("target-added")
	return true
end

function AutoRaidAssist:AddTargetFromFriend(friend)
	local ContactIdentity = GetContactIdentity()
	if not ContactIdentity then
		DebugLog("AddTargetFromFriend failed reason=missingIdentity")
		return false, "missingIdentity"
	end
	if not IsReadableTable(friend) then return false, "invalid" end
	local key = ResolveFriendContactKey(ContactIdentity, friend)
	if not key then
		DebugLog("AddTargetFromFriend failed reason=invalid")
		return false, "invalid"
	end
	local kind = ContactIdentity:SplitContactKey(key)
	local displayName = self:GetFriendDisplayName(friend)
	local source = GetFriendCandidateSource(friend, kind)
	DebugLog("AddTargetFromFriend resolved key=%s source=%s display=%s", DebugValue(key), DebugValue(source), DebugValue(displayName))
	return self:AddTarget(key, source, displayName)
end

function AutoRaidAssist:AddTargetFromCandidate(candidate)
	if type(candidate) ~= "table" then
		DebugLog("AddTargetFromCandidate failed reason=invalid")
		return false, "invalid"
	end
	DebugLog(
		"AddTargetFromCandidate kind=%s key=%s display=%s source=%s",
		DebugValue(candidate.kind),
		DebugValue(candidate.key),
		DebugValue(candidate.displayName),
		DebugValue(candidate.source)
	)
	if candidate.key then
		return self:AddTarget(candidate.key, candidate.source or "manual", candidate.displayName)
	end
	if candidate.friend then
		return self:AddTargetFromFriend(candidate.friend)
	end
	return false, "invalid"
end

function AutoRaidAssist:AddManualCharacterTarget(value)
	local ContactIdentity = GetContactIdentity()
	if not ContactIdentity then
		DebugLog("AddManualCharacterTarget failed value=%s reason=missingIdentity", DebugValue(value))
		return false, "missingIdentity"
	end
	local cleanValue = ContactIdentity:CleanString(value)
	if UsesRegionalNames() then
		local normalized = ContactIdentity:NormalizePlayerName(cleanValue)
		-- A first name alone must never select every character sharing it.
		if not normalized or not normalized:match("^[^%s%-]+[%s%-]+[^%s%-]+$") then
			return false, "invalidCharacter"
		end
		return self:AddTarget(ContactIdentity:GetContactKeyFromPlayerName(normalized), "manual", normalized)
	end
	if not cleanValue or not cleanValue:find("-", 1, true) then
		DebugLog("AddManualCharacterTarget failed value=%s clean=%s reason=invalidCharacter", DebugValue(value), DebugValue(cleanValue))
		return false, "invalidCharacter"
	end
	local characterName, realmName = strsplit("-", cleanValue, 2)
	if not characterName or characterName == "" or not realmName or realmName == "" then
		DebugLog("AddManualCharacterTarget failed value=%s clean=%s reason=invalidCharacterParts", DebugValue(value), DebugValue(cleanValue))
		return false, "invalidCharacter"
	end
	local key = ContactIdentity:GetContactKeyFromPlayerName(characterName, realmName)
	if not key then
		DebugLog("AddManualCharacterTarget failed value=%s clean=%s reason=missingKey", DebugValue(value), DebugValue(cleanValue))
		return false, "invalidCharacter"
	end
	DebugLog("AddManualCharacterTarget resolved value=%s clean=%s key=%s", DebugValue(value), DebugValue(cleanValue), DebugValue(key))
	return self:AddTarget(key, "manual", ContactIdentity:NormalizePlayerName(characterName, realmName))
end

function AutoRaidAssist:RemoveTarget(contactKey)
	local ContactIdentity = GetContactIdentity()
	local db = self:GetDB()
	if not (ContactIdentity and db) then
		DebugLog("RemoveTarget failed key=%s reason=missingIdentityOrDB", DebugValue(contactKey))
		return false
	end
	local lookupKey = ContactIdentity:NormalizeLookupKey(CanonicalContactKey(ContactIdentity, contactKey))
	if not lookupKey then
		DebugLog("RemoveTarget failed key=%s reason=invalidLookup", DebugValue(contactKey))
		return false
	end
	for index, target in ipairs(db.targets) do
		if ContactIdentity:NormalizeLookupKey(target.key or target.id) == lookupKey then
			table.remove(db.targets, index)
			NotifySettingsChanged()
			self:InvalidateCandidateCache()
			self:RemoveQueuedPromotion(lookupKey)
			self:CancelPromotionRetryTimer(lookupKey)
			self:ResetPromotionAttemptCount(lookupKey)
			if type(self.demotedLookupKeys) == "table" then
				self.demotedLookupKeys[lookupKey] = nil
			end
			DebugLog("RemoveTarget key=%s lookup=%s remainingTargets=%d", DebugValue(contactKey), DebugValue(lookupKey), #db.targets)
			return true
		end
	end
	DebugLog("RemoveTarget skipped key=%s lookup=%s reason=notFound", DebugValue(contactKey), DebugValue(lookupKey))
	return false
end

function AutoRaidAssist:GetFriendDisplayName(friend)
	if not IsReadableTable(friend) then
		return nil
	end
	local FriendsList = GetFriendsList()
	if FriendsList and FriendsList.GetDisplayName and type(friend) == "table" then
		local name = FriendsList:GetDisplayName(friend)
		if not IsSecret(name) and type(name) == "string" and name ~= "" then
			return name
		end
	end
	local identity = GetContactIdentity()
	return identity and identity:FirstCleanString(friend.displayName, friend.accountName, friend.battleTag, friend.name, friend.characterName)
end

function AutoRaidAssist:InvalidateCandidateCache()
	self.candidateCache = nil
	self.candidateSourceVersion = (self.candidateSourceVersion or 0) + 1
end

local function GetRaidIndexFromUnit(unit)
	if IsSecret(unit) or type(unit) ~= "string" then
		return nil
	end
	return tonumber(unit:match("^raid(%d+)$"))
end

local function SplitRosterPlayerName(fullName)
	if IsSecret(fullName) or type(fullName) ~= "string" or fullName == "" then
		return nil, nil
	end
	if UsesRegionalNames() then
		local identity = GetContactIdentity()
		return identity and identity:NormalizePlayerName(fullName) or nil, nil
	end
	local name, realm = fullName:match("^([^-]+)%-(.+)$")
	if name and name ~= "" then
		return name, realm
	end
	return fullName, nil
end

function AutoRaidAssist:GetUnitRosterInfo(unit)
	local raidIndex = GetRaidIndexFromUnit(unit)
	if not (raidIndex and GetRaidRosterInfo) then
		return nil, nil, nil
	end
	local rosterName, rank = GetRaidRosterInfo(raidIndex)
	if IsSecret(rank) then rank = nil end
	local name, realm = SplitRosterPlayerName(rosterName)
	if not name then
		return nil, nil, rank
	end
	realm = realm or CurrentRealm()
	return name, realm, rank
end

function AutoRaidAssist:GetUnitNameParts(unit)
	if IsSecret(unit) or type(unit) ~= "string" then
		return nil, nil, nil
	end
	if UsesRegionalNames() then
		-- Camelot's unmodified unit name joins first name and surname. The
		-- second name part must never be interpreted as a realm or stripped.
		local name = BFL.GetUnmodifiedUnitFullName and BFL.GetUnmodifiedUnitFullName(unit)
		if not name and UnitName then
			local first, surname = UnitName(unit)
			if not IsSecret(first) and not IsSecret(surname) then
				local identity = GetContactIdentity()
				name = identity and identity:NormalizePlayerName(first, surname)
			end
		end
		local rosterName, _, rank = self:GetUnitRosterInfo(unit)
		local identity = GetContactIdentity()
		return identity and identity:NormalizePlayerName(name or rosterName) or nil, nil, rank
	end
	local name, realm
	if UnitFullName then
		name, realm = UnitFullName(unit)
	end
	if IsSecret(name) or IsSecret(realm) then return nil, nil, nil end
	if not name and UnitName then
		name, realm = UnitName(unit)
	end
	if IsSecret(name) or IsSecret(realm) then return nil, nil, nil end

	local rosterName, rosterRealm, rosterRank = self:GetUnitRosterInfo(unit)
	if not name then
		name, realm = rosterName, rosterRealm
	elseif not realm or realm == "" then
		realm = rosterRealm
	end
	if not realm or realm == "" then
		realm = CurrentRealm()
	end
	return name, realm, rosterRank
end

function AutoRaidAssist:GetUnitDebugName(unit)
	local name, realm = self:GetUnitNameParts(unit)
	if not name or name == "" then
		return nil
	end
	if UsesRegionalNames() then return name end
	if realm and realm ~= "" then
		return name .. "-" .. realm
	end
	return name
end

function AutoRaidAssist:GetUnitPromotionName(unit)
	local name, realm = self:GetUnitNameParts(unit)
	if not name or name == "" then
		return nil
	end
	if UsesRegionalNames() then return name end

	local hasUnit = HasReadableUnit(unit)
	local isSameRealm = false
	if hasUnit and UnitRealmRelationship and LE_REALM_RELATION_SAME then
		local relation = UnitRealmRelationship(unit)
		if IsSecret(relation) then return nil end
		isSameRealm = relation == LE_REALM_RELATION_SAME
	elseif realm and GetNormalizedRealmName then
		isSameRealm = realm == CurrentRealm()
	end

	if realm and realm ~= "" and not isSameRealm then
		return name .. "-" .. realm
	end
	return name
end

function AutoRaidAssist:GetUnitContactKey(unit)
	local ContactIdentity = GetContactIdentity()
	if not ContactIdentity or not unit then
		return nil
	end
	local name, realm = self:GetUnitNameParts(unit)
	return ContactIdentity:GetContactKeyFromPlayerName(name, realm)
end

function AutoRaidAssist:GetLookupKeyFromNameOrUnit(nameOrUnit)
	local ContactIdentity = GetContactIdentity()
	if not (ContactIdentity and type(nameOrUnit) == "string" and nameOrUnit ~= "") then
		return nil
	end
	if BFL.IsSecret and BFL:IsSecret(nameOrUnit) then
		return nil
	end

	local contactKey
	if ReadBoolean(UnitExists, nameOrUnit) or GetRaidIndexFromUnit(nameOrUnit) then
		contactKey = self:GetUnitContactKey(nameOrUnit)
	end
	if not contactKey then
		local name, realm = SplitRosterPlayerName(nameOrUnit)
		contactKey = ContactIdentity:GetContactKeyFromPlayerName(name, realm)
	end
	return ContactIdentity:NormalizeLookupKey(contactKey)
end

function AutoRaidAssist:ClearDemotedTargets(reason)
	if type(self.demotedLookupKeys) ~= "table" then
		return
	end
	local count = CountTableKeys(self.demotedLookupKeys)
	self.demotedLookupKeys = nil
	DebugLog("ClearDemotedTargets reason=%s cleared=%d", DebugValue(reason), count)
end

function AutoRaidAssist:RememberDemotedTarget(nameOrUnit)
	local lookupKey = self:GetLookupKeyFromNameOrUnit(nameOrUnit)
	if not lookupKey then
		DebugLog("RememberDemotedTarget skipped value=%s reason=missingLookup", DebugValue(nameOrUnit))
		return false
	end
	if type(self.demotedLookupKeys) ~= "table" then
		self.demotedLookupKeys = {}
	end
	self.demotedLookupKeys[lookupKey] = true
	self:RemoveQueuedPromotion(lookupKey)
	self:CancelPromotionRetryTimer(lookupKey)
	self:ResetPromotionAttemptCount(lookupKey)
	DebugLog("RememberDemotedTarget lookup=%s value=%s", DebugValue(lookupKey), DebugValue(nameOrUnit))
	return true
end

function AutoRaidAssist:IsDemotedLookupKey(lookupKey)
	return lookupKey ~= nil and type(self.demotedLookupKeys) == "table" and self.demotedLookupKeys[lookupKey] == true
end

function AutoRaidAssist:BuildCurrentRaidLookupKeySet(ContactIdentity)
	local keySet = {}
	ContactIdentity = ContactIdentity or GetContactIdentity()
	if not (ContactIdentity and IsActiveRaidContext() and GetNumGroupMembers) then
		return keySet
	end

	local count = GetNumGroupMembers() or 0
	for index = 1, count do
		local lookupKey = ContactIdentity:NormalizeLookupKey(self:GetUnitContactKey("raid" .. tostring(index)))
		if lookupKey then
			keySet[lookupKey] = true
		end
	end
	return keySet
end

function AutoRaidAssist:PruneDemotedTargetsForCurrentRaid(reason)
	if type(self.demotedLookupKeys) ~= "table" then
		return 0
	end

	local currentKeys = self:BuildCurrentRaidLookupKeySet()
	local removed = 0
	for lookupKey in pairs(self.demotedLookupKeys) do
		if not currentKeys[lookupKey] then
			self.demotedLookupKeys[lookupKey] = nil
			self:RemoveQueuedPromotion(lookupKey)
			self:CancelPromotionRetryTimer(lookupKey)
			self:ResetPromotionAttemptCount(lookupKey)
			if type(self.lastPromotionAttempt) == "table" then
				self.lastPromotionAttempt[lookupKey] = nil
			end
			removed = removed + 1
		end
	end
	if CountTableKeys(self.demotedLookupKeys) == 0 then
		self.demotedLookupKeys = nil
	end
	if removed > 0 then
		DebugLog(
			"PruneDemotedTargetsForCurrentRaid reason=%s removed=%d remaining=%d",
			DebugValue(reason),
			removed,
			CountTableKeys(self.demotedLookupKeys)
		)
	end
	return removed
end

function AutoRaidAssist:AddGameAccountKey(gameAccountInfo, keySet)
	if not IsReadableTable(gameAccountInfo) then return end
	if not IsWoWGameAccount(gameAccountInfo) then
		DebugLog(
			"AddGameAccountKey skipped character=%s realm=%s client=%s online=%s reason=notWowGameAccount",
			DebugValue(gameAccountInfo and gameAccountInfo.characterName),
			DebugValue(gameAccountInfo and gameAccountInfo.realmName),
			DebugValue(gameAccountInfo and gameAccountInfo.clientProgram),
			DebugValue(gameAccountInfo and gameAccountInfo.isOnline)
		)
		return
	end
	local ContactIdentity = GetContactIdentity()
	if not ContactIdentity then
		DebugLog("AddGameAccountKey skipped reason=missingIdentity")
		return
	end
	local name = ContactIdentity:CleanString(gameAccountInfo.characterName)
	local realm = not UsesRegionalNames() and ContactIdentity:CleanString(gameAccountInfo.realmName) or nil
	local key = ContactIdentity:GetContactKeyFromPlayerName(name, realm)
	if key then
		local lookupKey = ContactIdentity:NormalizeLookupKey(key)
		if lookupKey then
			keySet[lookupKey] = true
			DebugLog(
				"AddGameAccountKey added key=%s lookup=%s character=%s realm=%s",
				DebugValue(key),
				DebugValue(lookupKey),
				DebugValue(gameAccountInfo.characterName),
				DebugValue(gameAccountInfo.realmName)
			)
		else
			DebugLog(
				"AddGameAccountKey skipped key=%s character=%s realm=%s reason=missingLookup",
				DebugValue(key),
				DebugValue(gameAccountInfo.characterName),
				DebugValue(gameAccountInfo.realmName)
			)
		end
	else
		DebugLog(
			"AddGameAccountKey skipped character=%s realm=%s reason=missingKey",
			DebugValue(gameAccountInfo.characterName),
			DebugValue(gameAccountInfo.realmName)
		)
	end
end

function AutoRaidAssist:AddBNetTargetGameKeys(target, keySet)
	local identity = GetContactIdentity()
	local value = identity and identity:CleanString(target and target.value)
	if not value then return end
	local wanted = value:lower()
	local numericTitle = value:match("^%d+$") ~= nil
	local savedName = numericTitle and identity:CleanString(target.displayName) or nil
	if numericTitle and not UsesRegionalNames() and (not savedName or not savedName:find("-", 1, true)) then
		return
	end
	local expectedCharacter = numericTitle and identity:NormalizePlayerName(savedName) or nil
	if numericTitle and (not expectedCharacter or not expectedCharacter:match("^[^%s%-]+[%s%-]+[^%s%-]+$")) then
		return
	end
	local function Matches(account)
		if not IsReadableTable(account) then return false end
		if numericTitle then
			local id = account.bnetAccountID
			if IsSecret(id) or type(id) ~= "number" or tostring(id) ~= value then return false end
			local character = GetTitleCharacterName(identity, account)
			return character ~= nil and character:lower() == expectedCharacter:lower()
		end
		local battleTag = identity:CleanString(account.battleTag)
		return battleTag ~= nil and battleTag:lower() == wanted
	end

	local FriendsList = GetFriendsList()
	if FriendsList and FriendsList.friendsList then
		for _, friend in ipairs(FriendsList.friendsList) do
			if Matches(friend) then
				if not numericTitle and IsReadableTable(friend.gameAccounts) then
					for _, gameAccountInfo in ipairs(friend.gameAccounts) do
						self:AddGameAccountKey(gameAccountInfo, keySet)
					end
				end
				self:AddGameAccountKey(friend.gameAccountInfo, keySet)
			end
		end
	end

	if not (BNGetNumFriends and BFL.GetBNetFriendInfo) then
		return
	end
	local numBNet = BNGetNumFriends() or 0
	if IsSecret(numBNet) or type(numBNet) ~= "number" then return end
	for friendIndex = 1, numBNet do
		local accountInfo = BFL.GetBNetFriendInfo(friendIndex)
		if Matches(accountInfo) then
			self:AddGameAccountKey(accountInfo.gameAccountInfo, keySet)
			local numGameAccounts = 0
			if not numericTitle and C_BattleNet and C_BattleNet.GetFriendNumGameAccounts then
				numGameAccounts = C_BattleNet.GetFriendNumGameAccounts(friendIndex) or 0
			end
			if IsSecret(numGameAccounts) or type(numGameAccounts) ~= "number" then numGameAccounts = 0 end
			for gameIndex = 1, numGameAccounts do
				local gameAccountInfo = BFL.GetBNetFriendGameAccountInfo
					and BFL.GetBNetFriendGameAccountInfo(friendIndex, gameIndex)
				self:AddGameAccountKey(gameAccountInfo, keySet)
			end
		end
	end
end

function AutoRaidAssist:BuildEffectiveTargetKeySet()
	local ContactIdentity = GetContactIdentity()
	local keySet = {}
	if not ContactIdentity then
		DebugLog("BuildEffectiveTargetKeySet failed reason=missingIdentity")
		return keySet
	end
	local targetCount = 0
	for _, target in ipairs(self:GetTargets()) do
		targetCount = targetCount + 1
		local kind = target.kind
		if not kind then
			kind = ContactIdentity:SplitContactKey(target.key or target.id)
		end
		if kind == "bnet" then
			self:AddBNetTargetGameKeys(target, keySet)
		else
			local lookupKey = ContactIdentity:NormalizeLookupKey(target.key or target.id)
			if lookupKey then
				keySet[lookupKey] = true
				DebugLog("BuildEffectiveTargetKeySet added direct target=%s lookup=%s kind=%s", DebugValue(target.key or target.id), DebugValue(lookupKey), DebugValue(kind))
			else
				DebugLog("BuildEffectiveTargetKeySet skipped target=%s reason=missingLookup", DebugValue(target.key or target.id))
			end
		end
	end
	DebugLog("BuildEffectiveTargetKeySet targets=%d effectiveKeys=%d", targetCount, CountTableKeys(keySet))
	return keySet
end

function AutoRaidAssist:ScheduleEvaluate(reason, delay)
	if not self:IsEnabled() then
		DebugLog("ScheduleEvaluate skipped reason=%s gate=disabled", DebugValue(reason))
		return
	end
	if not IsActiveRaidContext() then
		DebugLog("ScheduleEvaluate skipped reason=%s gate=notRaidGroup", DebugValue(reason))
		return
	end
	self.raidContextActive = true
	delay = delay or EVALUATE_DELAY
	if self.pendingTimer and self.pendingTimer.Cancel then
		self.pendingTimer:Cancel()
		DebugLog("ScheduleEvaluate canceled previous pending timer")
	end
	if C_Timer and C_Timer.NewTimer then
		DebugLog("ScheduleEvaluate reason=%s delay=%.2f", DebugValue(reason), delay)
		self.pendingTimer = C_Timer.NewTimer(delay, function()
			AutoRaidAssist.pendingTimer = nil
			AutoRaidAssist:Evaluate(reason)
		end)
	else
		DebugLog("ScheduleEvaluate immediate reason=%s reason=noTimerAPI", DebugValue(reason))
		self:Evaluate(reason)
	end
end

function AutoRaidAssist:CancelRosterRetryTimers()
	if type(self.rosterRetryTimers) ~= "table" then
		DebugLog("CancelRosterRetryTimers skipped reason=noTimers")
		return
	end
	local canceled = 0
	for _, timer in pairs(self.rosterRetryTimers) do
		if timer and timer.Cancel then
			timer:Cancel()
			canceled = canceled + 1
		end
	end
	self.rosterRetryTimers = {}
	DebugLog("CancelRosterRetryTimers canceled=%d", canceled)
end

function AutoRaidAssist:ScheduleRosterEvaluate(reason)
	if not IsActiveRaidContext() then
		if self.raidContextActive then
			self:DeactivateRaidContext(reason or "roster")
		end
		return
	end
	self.raidContextActive = true
	DebugLog("ScheduleRosterEvaluate reason=%s", DebugValue(reason))
	self:PruneDemotedTargetsForCurrentRaid(reason or "roster")
	self:ScheduleEvaluate(reason)
	if not (self:IsEnabled() and C_Timer and C_Timer.NewTimer) then
		DebugLog(
			"ScheduleRosterEvaluate settle retries skipped enabled=%s hasTimerAPI=%s",
			DebugValue(self:IsEnabled()),
			DebugValue(C_Timer and C_Timer.NewTimer ~= nil)
		)
		return
	end

	self:CancelRosterRetryTimers()
	self.rosterRetryTimers = {}
	for index, delay in ipairs(ROSTER_SETTLE_DELAYS) do
		DebugLog("ScheduleRosterEvaluate settleRetry index=%d delay=%.2f reason=%s", index, delay, DebugValue(reason))
		self.rosterRetryTimers[index] = C_Timer.NewTimer(delay, function()
			if AutoRaidAssist.rosterRetryTimers then
				AutoRaidAssist.rosterRetryTimers[index] = nil
			end
			DebugLog("Roster settle retry fired index=%d reason=%s", index, DebugValue(reason))
			AutoRaidAssist:PruneDemotedTargetsForCurrentRaid((reason or "roster") .. "-settle")
			AutoRaidAssist:Evaluate((reason or "roster") .. "-settle")
		end)
	end
end

function AutoRaidAssist:GetPromotionGateStatus(reason)
	reason = reason or "unknown"
	local status = {
		reason = reason,
		enabled = self:IsEnabled(),
		targetCount = self:GetTargetCount(),
		inRaid = ReadBoolean(IsInRaid),
		inGroup = ReadBoolean(IsInGroup),
		leader = ReadBoolean(UnitIsGroupLeader, "player"),
		assistant = ReadBoolean(UnitIsGroupAssistant, "player"),
		groupMembers = GetNumGroupMembers and GetNumGroupMembers() or 0,
		inCombat = InCombatLockdown and InCombatLockdown() == true,
		promotionRestricted = IsPromotionActionRestricted(),
		bflActionRestricted = GetBFLActionRestrictedState(),
		hasGetNumGroupMembers = GetNumGroupMembers ~= nil,
		hasPromote = BFL and BFL.PromoteToAssistant ~= nil,
	}
	if IsInInstance then
		status.inInstance, status.instanceType = IsInInstance()
	end

	if not status.enabled then
		status.ok = false
		status.gate = "disabled"
	elseif status.targetCount == 0 then
		status.ok = false
		status.gate = "noTargets"
	elseif not status.inRaid then
		status.ok = false
		status.gate = "notRaidGroup"
	elseif not status.leader then
		status.ok = false
		status.gate = "notGroupLeader"
	elseif status.promotionRestricted then
		status.ok = false
		status.gate = "actionRestricted"
		status.retryOnRegen = true
	elseif not (status.hasGetNumGroupMembers and status.hasPromote) then
		status.ok = false
		status.gate = "missingAPI"
	else
		status.ok = true
		status.gate = "ok"
	end
	return status
end

function AutoRaidAssist:CanPromoteNow(reason)
	local status = self:GetPromotionGateStatus(reason)
	if not status.ok then
		if status.gate == "notRaidGroup" then
			self:ClearDemotedTargets("not-raid")
		elseif status.gate == "actionRestricted" then
			self.needsCombatRetry = true
		end

		DebugLog(
			"CanPromoteNow reason=%s result=false gate=%s targets=%d isInRaid=%s leader=%s members=%d inCombat=%s promotionRestricted=%s bflActionRestricted=%s",
			DebugValue(status.reason),
			DebugValue(status.gate),
			status.targetCount,
			DebugValue(status.inRaid),
			DebugValue(status.leader),
			status.groupMembers,
			DebugValue(status.inCombat),
			DebugValue(status.promotionRestricted),
			DebugValue(status.bflActionRestricted)
		)
		return false
	end

	DebugLog(
		"CanPromoteNow reason=%s result=true targets=%d members=%d isInRaid=%s leader=%s inCombat=%s bflActionRestricted=%s",
		DebugValue(status.reason),
		status.targetCount,
		status.groupMembers,
		DebugValue(status.inRaid),
		DebugValue(status.leader),
		DebugValue(status.inCombat),
		DebugValue(status.bflActionRestricted)
	)
	return true
end

function AutoRaidAssist:GetNotPromotableReason(unit)
	local rosterName, _, rosterRank = self:GetUnitNameParts(unit)
	if not HasReadableUnit(unit) and (not rosterName or rosterName == "") then
		return "missingUnit"
	end
	local isPlayer = ReadBoolean(UnitIsUnit, unit, "player")
	if UnitIsUnit and isPlayer == nil then return "restrictedUnit" end
	if isPlayer then
		return "player"
	end
	if rosterRank == 2 then
		return "leader"
	end
	if rosterRank == 1 then
		return "alreadyAssistant"
	end
	local isLeader = ReadBoolean(UnitIsGroupLeader, unit)
	local isAssistant = ReadBoolean(UnitIsGroupAssistant, unit)
	if (UnitIsGroupLeader and isLeader == nil) or (UnitIsGroupAssistant and isAssistant == nil) then
		return "restrictedRank"
	end
	if isLeader then
		return "leader"
	end
	if isAssistant then
		return "alreadyAssistant"
	end
	return nil
end

function AutoRaidAssist:IsPromotableUnit(unit)
	return self:GetNotPromotableReason(unit) == nil
end

function AutoRaidAssist:FindPromotableUnitForLookupKey(lookupKey, ContactIdentity)
	if not (lookupKey and ContactIdentity and GetNumGroupMembers) then
		DebugLog(
			"FindPromotableUnitForLookupKey failed lookup=%s hasIdentity=%s hasGroupAPI=%s",
			DebugValue(lookupKey),
			DebugValue(ContactIdentity ~= nil),
			DebugValue(GetNumGroupMembers ~= nil)
		)
		return nil
	end

	local count = GetNumGroupMembers() or 0
	for index = 1, count do
		local unit = "raid" .. tostring(index)
		if self:IsPromotableUnit(unit) then
			local unitKey = self:GetUnitContactKey(unit)
			if ContactIdentity:NormalizeLookupKey(unitKey) == lookupKey then
				DebugLog(
					"FindPromotableUnitForLookupKey lookup=%s matched unit=%s name=%s key=%s",
					DebugValue(lookupKey),
					unit,
					DebugValue(self:GetUnitDebugName(unit)),
					DebugValue(unitKey)
				)
				return unit
			end
		end
	end
	DebugLog("FindPromotableUnitForLookupKey lookup=%s no promotable unit found members=%d", DebugValue(lookupKey), count)
	return nil
end

function AutoRaidAssist:CollectPromotionCandidates(targetKeys, ContactIdentity, now)
	local candidates = {}
	if not (targetKeys and ContactIdentity and GetNumGroupMembers) then
		DebugLog(
			"CollectPromotionCandidates failed hasTargetKeys=%s hasIdentity=%s hasGroupAPI=%s",
			DebugValue(targetKeys ~= nil),
			DebugValue(ContactIdentity ~= nil),
			DebugValue(GetNumGroupMembers ~= nil)
		)
		return candidates
	end

	local seen = {}
	if type(self.promotionQueueLookup) == "table" then
		for lookupKey in pairs(self.promotionQueueLookup) do
			seen[lookupKey] = true
		end
	end

	local count = GetNumGroupMembers() or 0
	DebugLog(
		"CollectPromotionCandidates start members=%d targetKeys=%d queuedSeen=%d",
		count,
		CountTableKeys(targetKeys),
		CountTableKeys(seen)
	)
	for index = 1, count do
		local unit = "raid" .. tostring(index)
		local unitName = self:GetUnitDebugName(unit)
		local unitKey = self:GetUnitContactKey(unit)
		local lookupKey = ContactIdentity:NormalizeLookupKey(unitKey)
		local notPromotableReason = self:GetNotPromotableReason(unit)
		if notPromotableReason then
			if lookupKey and targetKeys[lookupKey] and notPromotableReason == "alreadyAssistant" then
				self:ResetPromotionAttemptCount(lookupKey)
				self:CancelPromotionRetryTimer(lookupKey)
			end
			DebugLog(
				"CandidateCheck unit=%s name=%s key=%s lookup=%s result=skip reason=%s",
				unit,
				DebugValue(unitName),
				DebugValue(unitKey),
				DebugValue(lookupKey),
				notPromotableReason
			)
		else
			if lookupKey and targetKeys[lookupKey] and self:IsDemotedLookupKey(lookupKey) then
				DebugLog(
					"CandidateCheck unit=%s name=%s key=%s lookup=%s result=skip reason=manuallyDemoted",
					unit,
					DebugValue(unitName),
					DebugValue(unitKey),
					DebugValue(lookupKey)
				)
			elseif lookupKey and targetKeys[lookupKey] and self:GetPromotionAttemptCount(lookupKey, now) >= PROMOTION_MAX_ATTEMPTS then
				DebugLog(
					"CandidateCheck unit=%s name=%s key=%s lookup=%s result=skip reason=maxAttempts attempts=%d",
					unit,
					DebugValue(unitName),
					DebugValue(unitKey),
					DebugValue(lookupKey),
					self:GetPromotionAttemptCount(lookupKey, now)
				)
			elseif lookupKey and targetKeys[lookupKey] and not seen[lookupKey] then
				local lastAttempt = self.lastPromotionAttempt[lookupKey] or 0
				local cooldownRemaining = PROMOTION_COOLDOWN - (now - lastAttempt)
				if cooldownRemaining <= 0 then
					seen[lookupKey] = true
					candidates[#candidates + 1] = lookupKey
					DebugLog(
						"CandidateCheck unit=%s name=%s key=%s lookup=%s result=queue",
						unit,
						DebugValue(unitName),
						DebugValue(unitKey),
						DebugValue(lookupKey)
					)
				else
					DebugLog(
						"CandidateCheck unit=%s name=%s key=%s lookup=%s result=skip reason=cooldown remaining=%.2f",
						unit,
						DebugValue(unitName),
						DebugValue(unitKey),
						DebugValue(lookupKey),
						cooldownRemaining
					)
					self:SchedulePromotionRetry(lookupKey, cooldownRemaining + PROMOTION_RETRY_GRACE, "candidate-cooldown")
				end
			elseif lookupKey and targetKeys[lookupKey] and seen[lookupKey] then
				DebugLog(
					"CandidateCheck unit=%s name=%s key=%s lookup=%s result=skip reason=alreadyQueuedOrSeen",
					unit,
					DebugValue(unitName),
					DebugValue(unitKey),
					DebugValue(lookupKey)
				)
			else
				DebugLog(
					"CandidateCheck unit=%s name=%s key=%s lookup=%s result=skip reason=noTargetMatch",
					unit,
					DebugValue(unitName),
					DebugValue(unitKey),
					DebugValue(lookupKey)
				)
			end
		end
	end
	DebugLog("CollectPromotionCandidates result count=%d", #candidates)
	return candidates
end

function AutoRaidAssist:ClearPromotionQueue()
	local queueLength = type(self.promotionQueue) == "table" and #self.promotionQueue or 0
	if self.promotionQueueTimer and self.promotionQueueTimer.Cancel then
		self.promotionQueueTimer:Cancel()
		DebugLog("ClearPromotionQueue canceled active queue timer")
	end
	self.promotionQueueTimer = nil
	self.promotionQueue = {}
	self.promotionQueueLookup = {}
	DebugLog("ClearPromotionQueue previousLength=%d", queueLength)
end

function AutoRaidAssist:CancelPromotionRetryTimer(lookupKey)
	if not lookupKey or type(self.promotionRetryTimers) ~= "table" then
		return
	end
	local timer = self.promotionRetryTimers[lookupKey]
	if timer and timer.Cancel then
		timer:Cancel()
	end
	self.promotionRetryTimers[lookupKey] = nil
	DebugLog("CancelPromotionRetryTimer lookup=%s", DebugValue(lookupKey))
end

function AutoRaidAssist:CancelPromotionRetryTimers()
	if type(self.promotionRetryTimers) ~= "table" then
		return
	end
	local canceled = 0
	for _, timer in pairs(self.promotionRetryTimers) do
		if timer and timer.Cancel then
			timer:Cancel()
			canceled = canceled + 1
		end
	end
	self.promotionRetryTimers = {}
	DebugLog("CancelPromotionRetryTimers canceled=%d", canceled)
end

function AutoRaidAssist:ResetPromotionAttemptCount(lookupKey)
	if not lookupKey or type(self.promotionAttemptCounts) ~= "table" then
		return
	end
	self.promotionAttemptCounts[lookupKey] = nil
	DebugLog("ResetPromotionAttemptCount lookup=%s", DebugValue(lookupKey))
end

function AutoRaidAssist:GetPromotionAttemptCount(lookupKey, now)
	if not lookupKey then
		return 0
	end
	if type(self.promotionAttemptCounts) ~= "table" then
		self.promotionAttemptCounts = {}
	end
	local entry = self.promotionAttemptCounts[lookupKey]
	if type(entry) ~= "table" then
		return 0
	end
	now = now or SafeTime()
	if (now - (entry.startedAt or now)) > PROMOTION_ATTEMPT_RESET then
		self.promotionAttemptCounts[lookupKey] = nil
		return 0
	end
	return entry.count or 0
end

function AutoRaidAssist:RecordPromotionAttempt(lookupKey, now)
	if not lookupKey then
		return 0
	end
	if type(self.promotionAttemptCounts) ~= "table" then
		self.promotionAttemptCounts = {}
	end
	now = now or SafeTime()
	local entry = self.promotionAttemptCounts[lookupKey]
	if type(entry) ~= "table" or (now - (entry.startedAt or now)) > PROMOTION_ATTEMPT_RESET then
		entry = {
			count = 0,
			startedAt = now,
		}
		self.promotionAttemptCounts[lookupKey] = entry
	end
	entry.count = (entry.count or 0) + 1
	entry.lastAt = now
	return entry.count
end

function AutoRaidAssist:SchedulePromotionRetry(lookupKey, delay, reason)
	if not lookupKey then
		DebugLog("SchedulePromotionRetry skipped reason=missingLookup")
		return false
	end
	if not self:IsEnabled() then
		DebugLog("SchedulePromotionRetry skipped lookup=%s reason=disabled", DebugValue(lookupKey))
		return false
	end
	delay = math.max(tonumber(delay) or EVALUATE_DELAY, EVALUATE_DELAY)
	if not (C_Timer and C_Timer.NewTimer) then
		DebugLog("SchedulePromotionRetry immediate lookup=%s reason=%s noTimerAPI=true", DebugValue(lookupKey), DebugValue(reason))
		self:ScheduleEvaluate(reason or "promotion-retry")
		return true
	end

	if type(self.promotionRetryTimers) ~= "table" then
		self.promotionRetryTimers = {}
	end
	local existingTimer = self.promotionRetryTimers[lookupKey]
	if existingTimer and existingTimer.Cancel then
		existingTimer:Cancel()
	end
	DebugLog(
		"SchedulePromotionRetry lookup=%s delay=%.2f reason=%s replaced=%s",
		DebugValue(lookupKey),
		delay,
		DebugValue(reason),
		DebugValue(existingTimer ~= nil)
	)
	self.promotionRetryTimers[lookupKey] = C_Timer.NewTimer(delay, function()
		if AutoRaidAssist.promotionRetryTimers then
			AutoRaidAssist.promotionRetryTimers[lookupKey] = nil
		end
		DebugLog("Promotion retry fired lookup=%s reason=%s", DebugValue(lookupKey), DebugValue(reason))
		AutoRaidAssist:Evaluate((reason or "promotion-retry") .. ":" .. tostring(lookupKey))
	end)
	return true
end

function AutoRaidAssist:RemoveQueuedPromotion(lookupKey)
	if not lookupKey or type(self.promotionQueue) ~= "table" then
		DebugLog("RemoveQueuedPromotion skipped lookup=%s reason=missingLookupOrQueue", DebugValue(lookupKey))
		return
	end

	if type(self.promotionQueueLookup) == "table" then
		self.promotionQueueLookup[lookupKey] = nil
	end
	local removed = 0
	for index = #self.promotionQueue, 1, -1 do
		if self.promotionQueue[index] == lookupKey then
			table.remove(self.promotionQueue, index)
			removed = removed + 1
		end
	end
	if #self.promotionQueue == 0 and self.promotionQueueTimer and self.promotionQueueTimer.Cancel then
		self.promotionQueueTimer:Cancel()
		self.promotionQueueTimer = nil
	end
	DebugLog("RemoveQueuedPromotion lookup=%s removed=%d queueLength=%d", DebugValue(lookupKey), removed, #self.promotionQueue)
end

function AutoRaidAssist:ScheduleNextQueuedPromotion(delayOverride)
	if self.promotionQueueTimer or type(self.promotionQueue) ~= "table" or #self.promotionQueue == 0 then
		DebugLog(
			"ScheduleNextQueuedPromotion skipped hasTimer=%s hasQueue=%s queueLength=%d",
			DebugValue(self.promotionQueueTimer ~= nil),
			DebugValue(type(self.promotionQueue) == "table"),
			type(self.promotionQueue) == "table" and #self.promotionQueue or 0
		)
		return
	end

	local delay = math.max(tonumber(delayOverride) or PROMOTION_QUEUE_DELAY, EVALUATE_DELAY)
	if C_Timer and C_Timer.NewTimer then
		DebugLog("ScheduleNextQueuedPromotion delay=%.2f queueLength=%d", delay, #self.promotionQueue)
		self.promotionQueueTimer = C_Timer.NewTimer(delay, function()
			AutoRaidAssist.promotionQueueTimer = nil
			AutoRaidAssist:ProcessPromotionQueue()
		end)
	else
		DebugLog("ScheduleNextQueuedPromotion immediate reason=noTimerAPI queueLength=%d", #self.promotionQueue)
		self:ProcessPromotionQueue()
	end
end

function AutoRaidAssist:EnqueuePromotionCandidates(candidates)
	if type(candidates) ~= "table" or #candidates == 0 then
		DebugLog("EnqueuePromotionCandidates skipped count=%d", type(candidates) == "table" and #candidates or 0)
		return false
	end

	if type(self.promotionQueue) ~= "table" then
		self.promotionQueue = {}
	end
	if type(self.promotionQueueLookup) ~= "table" then
		self.promotionQueueLookup = {}
	end

	local added = false
	local addedCount = 0
	for _, lookupKey in ipairs(candidates) do
		if lookupKey and not self.promotionQueueLookup[lookupKey] then
			self.promotionQueue[#self.promotionQueue + 1] = lookupKey
			self.promotionQueueLookup[lookupKey] = true
			added = true
			addedCount = addedCount + 1
			DebugLog("EnqueuePromotionCandidates added lookup=%s queueLength=%d", DebugValue(lookupKey), #self.promotionQueue)
		else
			DebugLog("EnqueuePromotionCandidates skipped lookup=%s reason=alreadyQueuedOrInvalid", DebugValue(lookupKey))
		end
	end

	if added and not self.promotionQueueTimer then
		DebugLog("EnqueuePromotionCandidates processing now added=%d queueLength=%d", addedCount, #self.promotionQueue)
		self:ProcessPromotionQueue()
	else
		DebugLog(
			"EnqueuePromotionCandidates result added=%d queueLength=%d hasTimer=%s",
			addedCount,
			#self.promotionQueue,
			DebugValue(self.promotionQueueTimer ~= nil)
		)
	end
	return added
end

function AutoRaidAssist:ProcessPromotionQueue()
	if type(self.promotionQueue) ~= "table" or #self.promotionQueue == 0 then
		DebugLog("ProcessPromotionQueue skipped reason=emptyQueue")
		self:ClearPromotionQueue()
		return false
	end

	DebugLog("ProcessPromotionQueue start queueLength=%d", #self.promotionQueue)
	if not self:CanPromoteNow("queue") then
		DebugLog("ProcessPromotionQueue stopping reason=CanPromoteNowFalse")
		self:ClearPromotionQueue()
		return false
	end

	local ContactIdentity = GetContactIdentity()
	if not ContactIdentity then
		DebugLog("ProcessPromotionQueue stopping reason=missingIdentity")
		self:ClearPromotionQueue()
		return false
	end

	local targetKeys = self:BuildEffectiveTargetKeySet()
	DebugLog("ProcessPromotionQueue targetKeys=%d", CountTableKeys(targetKeys))
	local now = SafeTime()
	local initialQueueLength = #self.promotionQueue
	local processed = 0
	local shortestCooldown
	while #self.promotionQueue > 0 and processed < initialQueueLength do
		processed = processed + 1
		local lookupKey = table.remove(self.promotionQueue, 1)
		self.promotionQueueLookup[lookupKey] = nil
		if targetKeys[lookupKey] then
			if self:IsDemotedLookupKey(lookupKey) then
				DebugLog("ProcessPromotionQueue skipped lookup=%s reason=manuallyDemoted", DebugValue(lookupKey))
			else
				local unit = self:FindPromotableUnitForLookupKey(lookupKey, ContactIdentity)
				if unit then
					local lastAttempt = self.lastPromotionAttempt[lookupKey] or 0
					local cooldownRemaining = PROMOTION_COOLDOWN - (now - lastAttempt)
					if cooldownRemaining <= 0 then
						local attemptCount = self:GetPromotionAttemptCount(lookupKey, now)
						if attemptCount >= PROMOTION_MAX_ATTEMPTS then
							DebugLog(
								"ProcessPromotionQueue skipped lookup=%s reason=maxAttempts attempts=%d",
								DebugValue(lookupKey),
								attemptCount
							)
						else
							local promotionName = self:GetUnitPromotionName(unit)
							local promotionKey = ContactIdentity:GetContactKeyFromPlayerName(promotionName)
							if not promotionName or ContactIdentity:NormalizeLookupKey(promotionKey) ~= lookupKey then
								self:ScheduleNextQueuedPromotion()
								return false
							end
							attemptCount = self:RecordPromotionAttempt(lookupKey, now)
							self.lastPromotionAttempt[lookupKey] = now
							DebugLog(
								"PromoteAttempt lookup=%s unit=%s name=%s apiName=%s attempt=%d/%d queueRemaining=%d",
								DebugValue(lookupKey),
								unit,
								DebugValue(self:GetUnitDebugName(unit)),
								DebugValue(promotionName),
								attemptCount,
								PROMOTION_MAX_ATTEMPTS,
								#self.promotionQueue
							)
							local promoted = BFL.PromoteToAssistant(promotionName, true)
							DebugLog(
								"PromoteAttempt dispatched lookup=%s unit=%s apiName=%s apiResult=%s",
								DebugValue(lookupKey),
								unit,
								DebugValue(promotionName),
								DebugValue(promoted)
							)
							self:SchedulePromotionRetry(
								lookupKey,
								PROMOTION_COOLDOWN + PROMOTION_RETRY_GRACE,
								"promotion-verify"
							)
							self:ScheduleNextQueuedPromotion()
							return true
						end
					else
						DebugLog(
							"ProcessPromotionQueue skipped lookup=%s reason=cooldown remaining=%.2f",
							DebugValue(lookupKey),
							cooldownRemaining
						)
						self.promotionQueue[#self.promotionQueue + 1] = lookupKey
						self.promotionQueueLookup[lookupKey] = true
						shortestCooldown = math.min(shortestCooldown or cooldownRemaining, cooldownRemaining)
					end
				else
					DebugLog("ProcessPromotionQueue skipped lookup=%s reason=noPromotableUnit", DebugValue(lookupKey))
				end
			end
		else
			DebugLog("ProcessPromotionQueue skipped lookup=%s reason=noLongerTarget", DebugValue(lookupKey))
		end
	end

	if shortestCooldown and type(self.promotionQueue) == "table" and #self.promotionQueue > 0 then
		local retryDelay = shortestCooldown + PROMOTION_RETRY_GRACE
		DebugLog(
			"ProcessPromotionQueue requeued cooldown targets queueLength=%d retryDelay=%.2f",
			#self.promotionQueue,
			retryDelay
		)
		self:ScheduleNextQueuedPromotion(retryDelay)
		return false
	end

	self:ClearPromotionQueue()
	DebugLog("ProcessPromotionQueue finished no promotions dispatched")
	return false
end

function AutoRaidAssist:Evaluate(reason)
	DebugLog("Evaluate start reason=%s", DebugValue(reason))
	if not self:CanPromoteNow("evaluate:" .. tostring(reason or "unknown")) then
		DebugLog("Evaluate stop reason=%s gate=CanPromoteNowFalse", DebugValue(reason))
		return false
	end

	local ContactIdentity = GetContactIdentity()
	if not ContactIdentity then
		DebugLog("Evaluate stop reason=%s gate=missingIdentity", DebugValue(reason))
		return false
	end

	local targetKeys = self:BuildEffectiveTargetKeySet()
	DebugLog("Evaluate reason=%s effectiveTargetKeys=%d", DebugValue(reason), CountTableKeys(targetKeys))
	local now = SafeTime()
	local candidates = self:CollectPromotionCandidates(targetKeys, ContactIdentity, now)
	local queued = self:EnqueuePromotionCandidates(candidates)
	DebugLog("Evaluate done reason=%s candidates=%d queued=%s", DebugValue(reason), #candidates, DebugValue(queued))
	return queued
end

AutoRaidAssist.GetEditorSources = function()
	return CANDIDATE_SOURCE_PRIORITY, CanonicalContactKey, CurrentRealm, GUILD_ROSTER_REFRESH_INTERVAL,
		GetContactIdentity, GetDB, GetFriendCandidateSource, GetFriendsList, HasReadableUnit,
		IsActiveRaidContext, IsReadableTable, IsSecret, MAX_SUGGESTIONS, MAX_TARGET_ROWS, ReadBoolean,
		ResolveFriendContactKey, SUGGESTION_ROW_HEIGHT, SafeTime, TARGET_ROW_HEIGHT, UsesRegionalNames
end

return AutoRaidAssist
