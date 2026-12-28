-- Local, opt-in contact associations. No social mutations or native UI hooks.
local _, BFL = ...
local Known = BFL:RegisterModule("KnownCharacters", {})
local MAX_CONTACTS, MAX_CHARACTERS = 200, 20
local TEXT_DETAILS = { "className", "raceName", "factionName" }
local RULESET_KEYS = {
	RULESET_TYPE_NORMAL = true, RULESET_TYPE_PVP = true, RULESET_TYPE_RP = true,
	RULESET_TYPE_RPPVP = true, RULESET_TYPE_HARDCORE = true,
}
local searchNames = setmetatable({}, { __mode = "k" })
local visibleTooltips = setmetatable({}, { __mode = "k" })
local titleSubjects = setmetatable({}, { __mode = "k" })

local function Secret(value) return BFL.IsSecret and BFL:IsSecret(value) end
local function SafeTable(value)
	return not Secret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end
local function PlainText(value)
	if Secret(value) or type(value) ~= "string" or #value > 128 or value:find("[|%c]") then return nil end
	value = value:match("^%s*(.-)%s*$")
	return value ~= "" and value or nil
end

local function Text(value)
	value = PlainText(value)
	return value and not value:find("[:#]") and value or nil
end
local function Number(value)
	return not Secret(value) and type(value) == "number" and value == value
		and value > 0 and value < math.huge and value % 1 == 0 and value or nil
end
local function CopyDetails(entry, source, fromGameAccount)
	if not SafeTable(source) then return end
	for _, field in ipairs(TEXT_DETAILS) do
		local value = PlainText(source[field])
		if value then entry[field] = value end
	end
	local level, zone, rulesetKey
	if fromGameAccount then
		level, zone = source.characterLevel, PlainText(source.areaName)
		if BFL.IsForever and BFL.GetWoWAccountLocation then
			local _, kind, _, presenceArea, key = BFL.GetWoWAccountLocation(source)
			if kind == "ruleset" then
				zone, rulesetKey = zone or PlainText(presenceArea), key
			end
		end
	else
		level, zone, rulesetKey = source.level, PlainText(source.zone), source.rulesetKey
	end
	if zone then entry.zone = zone end
	level = Number(level)
	if level and level <= 2147483647 then entry.level = level end
	rulesetKey = PlainText(rulesetKey)
	if RULESET_KEYS[rulesetKey] then entry.rulesetKey = rulesetKey end
end

local function ReadCharacter(entry)
	if not SafeTable(entry) or Secret(entry.source) then return nil end
	local name, stamp = Text(entry.name), Number(entry.lastSeen)
	if not name or (entry.source ~= "manual" and (entry.source ~= "observed" or not stamp)) then return nil end
	return name, stamp
end

local function InvalidateSearch(group)
	if group then searchNames[group] = nil end
	BFL.KnownCharactersSearchVersion = (BFL.KnownCharactersSearchVersion or 0) + 1
end

local function RefreshActiveSearch()
	local friends = BFL:GetModule("FriendsList")
	if friends and not Secret(friends.searchText) and type(friends.searchText) == "string"
		and friends.searchText ~= "" and BFL.ScheduleFriendsListRefresh then
		BFL:ScheduleFriendsListRefresh("search")
	end
end

local function InCombat() return InCombatLockdown and InCombatLockdown() end
local function Count(values) local count = 0; for _ in pairs(values) do count = count + 1 end; return count end
local function Region()
	if type(GetCurrentRegion) ~= "function" then return nil end
	local ok, value = pcall(GetCurrentRegion)
	return ok and Number(value) or nil
end
local function Scope()
	local project, region = Number(WOW_PROJECT_ID), Region()
	if not project or not region then return nil end
	return (BFL.IsForever and "forever:" or "wow:") .. project .. ":" .. region, project, region
end
local function BattleTag(value)
	if Secret(value) or type(value) ~= "string" or #value > 128 or value:find("[|%c:]") then return nil end
	return value:match("^[^#%s]+#%d+$") and value:lower() or nil
end

local function AccountOwner(account, scope, note)
	if BFL.IsForever and BFL.IsTitleFriend and BFL.IsTitleFriend(account) then
		local notes = BFL.FriendNotes
		local uid = notes.GetTitleFriendUID(account)
		local text, marker = notes.SplitTitleGroupNote(note)
		local db = uid and marker and note == notes.AppendTitleGroupToken(text, marker) and BFL:GetModule("DB")
		-- The roster scan already verifies uniqueness. Also match this snapshot
		-- so an old row or reused account ID cannot claim another contact.
		if db and db:GetVerifiedTitleFriendToken(uid, false, true) == marker then
			return "t:" .. scope .. ":" .. marker
		end
		return nil
	end
	local tag = BattleTag(account.battleTag)
	if tag then return "b:" .. scope .. ":" .. tag end
end

local function NativeAccount(friend)
	local account = friend.accountInfo
	if SafeTable(account) then return account, account.note end
	local note = friend.rawNote
	if not Secret(note) and note == nil then note = friend.note end
	return friend, note
end

local function IsTitleOwner(owner)
	return owner and owner:sub(1, 2) == "t:"
end

local function TitleOwnerMarker(owner)
	return owner:match("([^:]+)$")
end
-- Private notes use the same project/region boundary as character history.
function Known:GetTitleMarkerForCurrentScope(owner)
	if not BFL.IsForever or Secret(owner) or type(owner) ~= "string" or not IsTitleOwner(owner) then return end
	local scope, marker = Scope(), TitleOwnerMarker(owner)
	if scope and marker and owner == "t:" .. scope .. ":" .. marker and BFL.FriendNotes.IsTitleFriendToken(marker) then
		return marker
	end
end

local function Name(value, realm)
	value = Text(value)
	if not value then return nil end
	if BFL.AreRegionalUniqueNamesEnabled and BFL.AreRegionalUniqueNamesEnabled() then
		-- Regional surnames are part of the identity, not a realm suffix.
		return value:gsub("%-", " "):gsub("%s+", " ")
	end
	local first, suffix = value:match("^(.-)%-(.+)$")
	if not first then first, suffix = value, Text(realm) end
	if not suffix or first == "" or first:find("%s") or suffix:gsub("%s+", "") == "" then return nil end -- Never guess a friend's realm.
	value = first .. "-" .. suffix:gsub("%s+", "")
	return Text(value)
end
local function CharacterKey(name) return name:lower() end
local function DisplayedCharacter(friend)
	if not SafeTable(friend) or Secret(friend.type) then return nil end
	if friend.type == "wow" then return Name(friend.name, friend.realmName) end
	if friend.type ~= "bnet" or Secret(friend.connected) or friend.connected == false
		or Secret(friend.knownCharacterAppearOffline) or friend.knownCharacterAppearOffline == true
		or Secret(friend.knownCharacterIsFriend) or friend.knownCharacterIsFriend == false
		or Secret(friend.appearOffline) or friend.appearOffline == true
		or Secret(friend.isFriend) or friend.isFriend == false then return nil end
	local game = friend.gameAccountInfo
	if not SafeTable(game) or Secret(game.isOnline) or game.isOnline ~= true
		or Secret(game.isAppearOffline) or game.isAppearOffline == true
		or Secret(game.clientProgram) or game.clientProgram ~= "WoW"
	then return nil end
	local project, region = Number(game.wowProjectID), Number(game.regionID)
	if not project or project ~= Number(WOW_PROJECT_ID) or not region or region ~= Region() then return nil end
	return Name(game.characterName, game.realmName)
end
function Known:DisplayedSpecCharacter(friend)
	local name = DisplayedCharacter(friend)
	return name and CharacterKey(name)
end

local function ValidOwner(owner)
	if Secret(owner) or type(owner) ~= "string" or #owner > 256 then return false end
	local kind, family, project, region, identity = owner:match("^([bpt]):([a-z]+):(%d+):(%d+):(.+)$")
	if (family ~= "wow" and family ~= "forever") or not Number(tonumber(project)) or not Number(tonumber(region)) then return false end
	if kind == "b" then return BattleTag(identity) == identity end
	if kind == "t" then return family == "forever" and BFL.FriendNotes.IsTitleFriendToken(identity) end
	local name = Text(identity)
	return name ~= nil and CharacterKey(name) == identity
end
local function Subject(owner, anchor, friend, titleUID)
	if not owner then return nil end
	if IsTitleOwner(owner) then
		local account = NativeAccount(friend)
		local subject = {
			bnetAccountID = titleUID and tonumber(titleUID:match("^bnet_(%d+)$")) or Number(account.bnetAccountID),
			friendLevel = Enum.BattleNetFriendLevel.Title,
			note = BFL.FriendNotes.AppendTitleGroupToken("", TitleOwnerMarker(owner)),
			characterName = anchor,
		}
		titleSubjects[subject] = owner
		return subject
	end
	if owner and owner:sub(1, 2) == "b:" then
		return { battleTag = BattleTag(owner:match("^b:[a-z]+:%d+:%d+:(.+)$")) }
	end
	local subject = { type = "wow", name = anchor }
	-- Pin character-only Title links to their own group, even if a different
	-- account also records that name while the menu is open.
	if friend.type ~= "wow" or titleSubjects[friend] then titleSubjects[subject] = owner end
	return subject
end
local function SafeGroup(group)
	return SafeTable(group) and SafeTable(group.characters)
end
local function Active(module, method, ...)
	if not module or type(module[method]) ~= "function" then return false end
	local ok, value = pcall(module[method], module, ...)
	if not ok or Secret(value) then return true end -- Unknown privacy state fails closed.
	return value ~= nil and value ~= false
end

-- Suppression is not a contact. true pauses an entire account, a set skips
-- only the named characters. Old account-wide blocks keep their original scope.
local MAX_SUPPRESSIONS = MAX_CONTACTS * MAX_CHARACTERS
local function Suppress(store, owner, key)
	if owner:sub(1, 2) == "p:" then return true end
	local existing = store.suppressed[owner]
	if existing == true then return true end
	if not existing and Count(store.suppressed) >= MAX_SUPPRESSIONS then return false end
	if not key then
		store.suppressed[owner] = true
	else
		if existing and not existing[key] and Count(existing) >= MAX_CONTACTS then return false end
		existing = existing or {}
		existing[key] = true
		store.suppressed[owner] = existing
	end
	return true
end

local function RestoreLink(store, owner, key)
	local excluded = store.suppressed[owner]
	if type(excluded) == "table" then
		excluded[key] = nil
		if not next(excluded) then store.suppressed[owner] = nil end
	end
end

function Known:Sanitize(store)
	local suppressed = {}
	if SafeTable(store.suppressed) then
		local total = 0
		for owner, value in pairs(store.suppressed) do
			total = total + 1
			if total > MAX_SUPPRESSIONS then break end
			if ValidOwner(owner) and owner:sub(1, 2) ~= "p:" then
				if Secret(value) or value == true then
					suppressed[owner] = true
				elseif SafeTable(value) then
					local keys, n = {}, 0
					for key, flag in pairs(value) do
						n = n + 1
						if n > MAX_CONTACTS then break end
						local name = Text(key)
						if name and not Secret(flag) and flag == true then keys[CharacterKey(name)] = true end
					end
					if next(keys) then suppressed[owner] = keys end
				end
			end
		end
	end
	store.suppressed = suppressed
	local contacts, scanned = {}, 0
	for owner, group in pairs(store.contacts) do
		scanned = scanned + 1; if scanned > MAX_CONTACTS then break end
		if ValidOwner(owner) and SafeGroup(group)
		then
			local safe = { characters = {} }
			if Secret(group.blocked) or group.blocked == true then Suppress(store, owner) end
			local characterCount = 0
			for _, entry in pairs(group.characters) do
				characterCount = characterCount + 1; if characterCount > MAX_CHARACTERS then break end
				local name, stamp = ReadCharacter(entry)
				if name then
					local character = { name = name, source = entry.source, lastSeen = stamp }
					CopyDetails(character, entry)
					if self.CopySpecChoices then self:CopySpecChoices(character, entry) end
					safe.characters[CharacterKey(name)] = character
				end
			end
			local main = Text(group.main)
			safe.main = main and safe.characters[main] and main or nil
			if next(safe.characters) then contacts[owner] = safe end
		end
	end
	store.contacts = contacts
	if self.SanitizeSpecColors then self:SanitizeSpecColors(store) end
	store.maxTooltipCharacters = math.min(10, Number(store.maxTooltipCharacters) or 3)
	self.validatedStore, self.validatedContacts = store, contacts
	InvalidateSearch()
end

function Known:GetStore(create)
	if not SafeTable(BetterFriendlistDB) then return nil end
	local store = BetterFriendlistDB.knownCharacters
	if not SafeTable(store) then
		if not create then return nil end
		store = { enabled = false, observeBattleNet = false, maxTooltipCharacters = 3, contacts = {} }
		BetterFriendlistDB.knownCharacters = store
	end
	if not SafeTable(store.contacts) then
		if not create then return nil end
		store.contacts = {}
	end
	if not Secret(store.enabled) and store.enabled == true
		and (self.validatedStore ~= store or self.validatedContacts ~= store.contacts)
	then self:Sanitize(store) end
	return store
end

function Known:IsEnabled()
	local store = self:GetStore(false)
	return store ~= nil and not Secret(store.enabled) and store.enabled == true
end

function Known:CanUse()
	if not self:IsEnabled() then return false end
	-- No display, edits or observation while privacy/preview mode is active.
	local streamer = BFL.StreamerMode or BFL:GetModule("StreamerMode")
	if Active(streamer, "IsActive") then return false end
	local preview = BFL:GetModule("PreviewMode")
	return not Active(preview, "IsComponentEnabled", "friends")
end

function Known:HideSurfaces(keepEditor)
	if not keepEditor then
		self.editorGeneration = (self.editorGeneration or 0) + 1
		local editor = BFL:GetModule("KnownCharacterEditor")
		if editor then editor:Hide() end
	end
	if self.dialog then self.dialog:Hide() end
	if FriendsTooltip and FriendsTooltip.KnownCharacterLines then
		for _, line in ipairs(FriendsTooltip.KnownCharacterLines) do line:SetText(""); line:Hide() end
	end
	for tooltip, owner in pairs(visibleTooltips) do
		if tooltip:GetOwner() == owner then tooltip:Hide() end
		visibleTooltips[tooltip] = nil
	end
end

function Known:SetSetting(key, value)
	if Secret(value) then return false end
	local store = self:GetStore(true)
	if not store then return false end
	if key == "enabled" or key == "observeBattleNet" then
		if type(value) ~= "boolean" then return false end
	elseif key == "maxTooltipCharacters" then
		value = Number(value)
		if not value then return false end
		value = math.max(1, math.min(10, value))
	else return false end
	if Secret(store[key]) or store[key] ~= value then
		store[key] = value
		self:HideSurfaces()
		if key == "enabled" then
			InvalidateSearch()
			RefreshActiveSearch()
			if self.RefreshSpecViews then self:RefreshSpecViews() end
		end
		if value == true and not Secret(store.observeBattleNet) and store.observeBattleNet == true
			and self:CanUse() and BFL.ScheduleFriendsListRefresh
		then
			BFL:ScheduleFriendsListRefresh("known-characters")
		end
	end
	return true
end

function Known:ResolveIdentity(friend)
	if not SafeTable(friend) or Secret(friend.type) or Secret(friend._isMock) or friend._isMock then return nil end
	local scope = Scope()
	if not scope then return nil end
	local game = SafeTable(friend.gameAccountInfo) and friend.gameAccountInfo or nil
	local name = Name(friend.characterName, friend.realmName)
	if not name and not Secret(friend.type) and friend.type == "wow" then name = Name(friend.name, friend.realmName) end
	if not name and game then name = Name(game.characterName, game.realmName) end
	local owner
	if BFL.IsForever then
		local account, note = NativeAccount(friend)
		owner = AccountOwner(account, scope, note)
	else
		owner = AccountOwner(friend, scope)
	end
	-- Account rows never borrow another account's links from a character
	-- name. Unlinked Title Friends may keep a local, character-only group.
	if not owner and friend.type ~= "wow" then
		if not (BFL.IsForever and BFL.IsTitleFriend and BFL.IsTitleFriend(NativeAccount(friend))) then return nil end
		name = DisplayedCharacter(friend)
	end
	if not owner and name then owner = "p:" .. scope .. ":" .. CharacterKey(name) end
	local expected = titleSubjects[friend]
	if expected and owner ~= expected then return nil end
	if owner then return owner, name, scope end
	return nil
end

local function AdoptLegacyTitleContact(self, owner, scope, name)
	if not IsTitleOwner(owner) or not name then return end
	local store = self:GetStore(false)
	local legacyKey = "p:" .. scope .. ":" .. CharacterKey(name)
	local legacy = store.contacts[legacyKey]
	local excluded = store.suppressed[owner]
	if not SafeGroup(legacy) or excluded == true then return end
	local group = store.contacts[owner]
	local total = group and Count(group.characters) or 0
	local incoming = {}
	for key, character in pairs(legacy.characters) do
		if not (excluded and excluded[key]) then
			if not group or not group.characters[key] then total = total + 1 end
			incoming[key] = character
		end
	end
	if total > MAX_CHARACTERS then return end
	if not group and next(incoming) then
		group = { characters = {} }
		store.contacts[owner] = group
	end
	for key, character in pairs(incoming) do
		self:Put(owner, character.name, character.source, character.lastSeen, character)
		local target = group.characters[key]
		if target and not target.specs and not target.specClass and self.CopySpecChoices then
			self:CopySpecChoices(target, character)
		end
	end
	if group and not group.main and legacy.main and incoming[legacy.main] then group.main = legacy.main end
	store.contacts[legacyKey] = nil
	InvalidateSearch()
end

function Known:FindOwner(friend)
	local owner, name, scope = self:ResolveIdentity(friend)
	if not owner then return nil end
	local store = self:GetStore(false)
	if not store then return owner, name, scope end
	if IsTitleOwner(owner) then AdoptLegacyTitleContact(self, owner, scope, name) end
	if SafeGroup(store.contacts[owner]) or owner:sub(1, 2) ~= "p:" or not name then return owner, name, scope end
	local match, titleUID, scanned = nil, nil, 0
	if friend.type ~= "wow" or titleSubjects[friend] then return owner, name, scope end
	for key, group in pairs(store.contacts) do
		scanned = scanned + 1; if scanned > MAX_CONTACTS then break end
		if not Secret(key) and type(key) == "string" and key:sub(3, #scope + 3) == scope .. ":" and SafeGroup(group) then
			local entry = group.characters[CharacterKey(name)]
			local recordedName = SafeTable(entry) and Text(entry.name)
			if recordedName and CharacterKey(recordedName) == CharacterKey(name) then
				local titleMatch = IsTitleOwner(key)
				local db = titleMatch and BFL:GetModule("DB")
				local uid = db and db:FindVerifiedTitleFriendUID(TitleOwnerMarker(key))
				if not titleMatch or uid then
					if match then return nil end -- Ambiguous associations never reveal a guessed account.
					match, titleUID = key, uid
				end
			end
		end
	end
	return match or owner, name, scope, titleUID
end

function Known:EnsureGroup(owner)
	local store = self:GetStore(true)
	if not store or not ValidOwner(owner) then return nil end
	if not SafeGroup(store.contacts[owner]) then
		if Count(store.contacts) >= MAX_CONTACTS then return nil end
		store.contacts[owner] = { characters = {} }
	end
	return store.contacts[owner]
end

function Known:Put(owner, name, source, timestamp, details, fromGameAccount)
	local group = self:EnsureGroup(owner)
	if not group then return false end
	local key = CharacterKey(name)
	local entry = group.characters[key]
	local previousName, previousStamp = ReadCharacter(entry)
	if not previousName then
		if Count(group.characters) >= MAX_CHARACTERS then return false end
		entry = { name = name, source = source }
		group.characters[key] = entry
		InvalidateSearch(group)
	end
	-- Observation enriches manual links without changing how they were established.
	if source == "manual" then
		entry.source = "manual"
		RestoreLink(self:GetStore(false), owner, key)
	end
	if timestamp and (not previousStamp or timestamp >= previousStamp) then
		entry.lastSeen = timestamp
		CopyDetails(entry, details, fromGameAccount)
	end
	return true
end

function Known:AddManual(friend, value)
	if not self:CanUse() or InCombat() then return false, BFL.L.KC_INVALID end
	local owner, anchor = self:FindOwner(friend)
	local name = Name(value)
	if not owner or not name then return false, BFL.L.KC_INVALID end
	local group = self:EnsureGroup(owner)
	if not group then return false, BFL.L.KC_FULL end
	-- A verified Title contact already has a stable owner. Its displayed
	-- character may have been explicitly unlinked earlier in the same editor.
	if IsTitleOwner(owner) or (owner:sub(1, 2) == "p:" and next(group.characters)) then anchor = nil end
	local needed = not group.characters[CharacterKey(name)] and 1 or 0
	if anchor and CharacterKey(anchor) ~= CharacterKey(name) and not group.characters[CharacterKey(anchor)] then needed = needed + 1 end
	if Count(group.characters) + needed > MAX_CHARACTERS then return false, BFL.L.KC_FULL end
	if anchor then self:Put(owner, anchor, "manual") end
	self:Put(owner, name, "manual")
	self:HideSurfaces(true)
	RefreshActiveSearch()
	if self.RefreshSpecViews then self:RefreshSpecViews() end
	return true, nil, name
end

local function IsVisibleAccount(account)
	return SafeTable(account) and not Secret(account._isMock) and not account._isMock
		and not Secret(account.isFriend) and account.isFriend ~= false
		and not Secret(account.appearOffline) and account.appearOffline ~= true
end

function Known:IsObservingBattleNet()
	if not self:CanUse() then return false end
	local store = self:GetStore(false)
	return not Secret(store.observeBattleNet) and store.observeBattleNet == true, store
end

local function ObservationOwner(self, account)
	local observing, store = self:IsObservingBattleNet()
	if not observing or not IsVisibleAccount(account) then return nil end
	local scope, project, region = Scope()
	if not scope then return nil end
	local owner = AccountOwner(account, scope, account.note)
	if not owner then return nil end
	if IsTitleOwner(owner) and account.isFriend ~= true then return nil end
	if store.suppressed[owner] == true then return nil end
	return owner, scope, project, region
end

local function ObserveGame(self, owner, scope, project, region, stamp, game)
	if not SafeTable(game) or Secret(game.isOnline) or game.isOnline ~= true
		or Secret(game.isAppearOffline) or game.isAppearOffline == true
		or Secret(game.clientProgram) or game.clientProgram ~= "WoW"
		or Number(game.wowProjectID) ~= project or Number(game.regionID) ~= region
	then return end
	local name = Name(game.characterName, game.realmName)
	if name then
		local excluded = self:GetStore(false).suppressed[owner]
		if excluded == true or (excluded and excluded[CharacterKey(name)]) then return end
		if IsTitleOwner(owner) then
			AdoptLegacyTitleContact(self, owner, scope, name)
		end
		-- Put copies only readable metadata into the existing history entry.
		self:Put(owner, name, "observed", stamp, game, true)
	end
end

local function ObserveAccount(self, account, indexedGames)
	local owner, scope, project, region = ObservationOwner(self, account)
	if not owner then return end
	local stamp
	if type(GetServerTime) == "function" then
		local ok, value = pcall(GetServerTime)
		if ok then stamp = value end
	end
	stamp = Number(stamp)
	if not stamp then return end
	ObserveGame(self, owner, scope, project, region, stamp, account.gameAccountInfo)
	if indexedGames then
		for i = 1, #indexedGames do ObserveGame(self, owner, scope, project, region, stamp, indexedGames[i]) end
	end
end

function Known:ObserveAccount(account)
	ObserveAccount(self, account)
end

-- Primary data and identity come from the same snapshot. Indexed rows require
-- the same verified owner and session ID at both ends of a synchronous batch.
local function MatchesIndexedFriend(friendIndex, owner, scope, id)
	local ok, snapshot = pcall(BFL.GetBNetFriendInfo, friendIndex)
	return ok and IsVisibleAccount(snapshot) and Number(snapshot.bnetAccountID) == id
		and (not IsTitleOwner(owner) or snapshot.isFriend == true)
		and AccountOwner(snapshot, scope, snapshot.note) == owner
end

function Known:BeginIndexedObservation(account, friendIndex)
	local owner, scope = ObservationOwner(self, account)
	local id = owner and Number(account.bnetAccountID)
	if not id or not Number(friendIndex) or type(BFL.GetBNetFriendInfo) ~= "function" then return nil end
	if not MatchesIndexedFriend(friendIndex, owner, scope, id) then return nil end
	return function(games)
		if not SafeTable(games) or not MatchesIndexedFriend(friendIndex, owner, scope, id) then return false end
		ObserveAccount(self, account, games)
		return true
	end
end

function Known:GetSearchNames(friend)
	if not self:CanUse() then return nil end
	local store = self:GetStore(false)
	if not next(store.contacts) then return nil end
	-- Search returns the owning contact. Reverse matches are for detail views.
	local owner, name, scope = self:ResolveIdentity(friend)
	local group = owner and store.contacts[owner]
	if not SafeGroup(group) and IsTitleOwner(owner) and name and not store.suppressed[owner] then
		group = store.contacts["p:" .. scope .. ":" .. CharacterKey(name)]
	end
	if not SafeGroup(group) then return nil end
	local names = searchNames[group]
	if names then return names end
	names = {}
	local compat = BFL.IntlCompat
	for _, entry in pairs(group.characters) do
		local name = ReadCharacter(entry)
		if name then
			names[#names + 1] = (compat and compat.NormalizeForSearch and compat.NormalizeForSearch(name))
				or (BFL.StripAccents and BFL:StripAccents(name)) or name:lower()
		end
	end
	searchNames[group] = names
	return names
end

function Known:GetEntries(friend)
	if not self:CanUse() then return {} end
	local owner = self:FindOwner(friend)
	local store = self:GetStore(false)
	local group = owner and store and store.contacts[owner]
	local entries = {}
	if not SafeGroup(group) then return entries end
	local scanned = 0
	for _, entry in pairs(group.characters) do
		scanned = scanned + 1; if scanned > MAX_CHARACTERS then break end
		local name, stamp = ReadCharacter(entry)
		if name then
			local character = { name = name, source = entry.source, lastSeen = stamp, isMain = Text(group.main) == CharacterKey(name) }
			CopyDetails(character, entry)
			if self.CopySpecChoices then self:CopySpecChoices(character, entry) end
			entries[#entries + 1] = character
		end
	end
	table.sort(entries, function(a, b)
		if a.isMain ~= b.isMain then return a.isMain end
		if a.lastSeen ~= b.lastSeen then return (a.lastSeen or 0) > (b.lastSeen or 0) end
		if a.source ~= b.source then return a.source == "manual" end
		return CharacterKey(a.name) < CharacterKey(b.name)
	end)
	return entries
end

function Known:SetMain(friend, name)
	if not self:CanUse() or InCombat() or Secret(name) then return false end
	local owner = self:FindOwner(friend)
	local group = owner and self:GetStore(false).contacts[owner]
	if not SafeGroup(group) then return false end
	if name ~= nil then
		name = Name(name)
		if not name or not ReadCharacter(group.characters[CharacterKey(name)]) then return false end
	end
	group.main = name and CharacterKey(name) or nil
	self:HideSurfaces(true)
	if self.RefreshSpecViews then self:RefreshSpecViews() end
	return true
end

function Known:Remove(friend, name)
	if InCombat() or not self:CanUse() then return false end
	name = Name(name)
	local owner = self:FindOwner(friend)
	local store = self:GetStore(false)
	local group = owner and store and store.contacts[owner]
	if not name or not SafeGroup(group) then return false end
	local key = CharacterKey(name)
	if not group.characters[key] or not Suppress(store, owner, key) then return false end
	group.characters[key] = nil
	if Text(group.main) == key then group.main = nil end
	InvalidateSearch(group)
	if next(group.characters) == nil then store.contacts[owner] = nil end
	self:HideSurfaces(true)
	RefreshActiveSearch()
	if self.RefreshSpecViews then self:RefreshSpecViews() end
	return true
end

function Known:ClearContact(friend)
	if InCombat() or not self:CanUse() then return false end
	local owner = self:FindOwner(friend)
	local store = self:GetStore(false)
	if not owner or not store or not store.contacts[owner] or not Suppress(store, owner) then return false end
	store.contacts[owner] = nil
	InvalidateSearch()
	self:HideSurfaces(true)
	RefreshActiveSearch()
	if self.RefreshSpecViews then self:RefreshSpecViews() end
	return true
end

function Known:Resume(friend)
	if not self:CanUse() or InCombat() then return false end
	local owner = self:FindOwner(friend)
	local store = owner and self:GetStore(false)
	if not store or store.suppressed[owner] ~= true then return false end
	store.suppressed[owner] = nil
	if BFL.ScheduleFriendsListRefresh then BFL:ScheduleFriendsListRefresh("known-characters") end
	return true
end

function Known:ClearAll()
	local store = self:GetStore(true)
	if store then
		store.contacts, store.suppressed, store.observeBattleNet = {}, {}, false
		InvalidateSearch()
	end
	self:HideSurfaces()
	RefreshActiveSearch()
	if self.RefreshSpecViews then self:RefreshSpecViews() end
end

function Known:GetTooltipEntries(friend, tooltip)
	-- Observe the scan's original focus and visibility state together. The
	-- compact snapshot retains observation fields when the option is enabled.
	if self:CanUse() and SafeTable(friend) and not Secret(friend.type) and friend.type == "bnet"
		and SafeTable(friend.knownCharacterPrimary) then
		local version = BFL.KnownCharactersSearchVersion
		self:ObserveAccount({ battleTag = friend.battleTag, friendLevel = friend.friendLevel,
			bnetAccountID = friend.bnetAccountID, note = friend.rawNote, gameAccountInfo = friend.knownCharacterPrimary,
			appearOffline = friend.knownCharacterAppearOffline, isFriend = friend.knownCharacterIsFriend, _isMock = friend._isMock })
		if version ~= BFL.KnownCharactersSearchVersion then RefreshActiveSearch() end
	end
	local entries = self:GetEntries(friend)
	if #entries == 0 then return nil end
	local summary = self.GetSpecSummary and self:GetSpecSummary(friend, entries)
	-- The native tooltip already names the displayed character. Keep it in the
	-- stored associations/menu, but reserve tooltip space for other characters.
	local current = DisplayedCharacter(friend)
	if current then
		local currentKey, others = CharacterKey(current), {}
		for _, entry in ipairs(entries) do
			if CharacterKey(entry.name) ~= currentKey then others[#others + 1] = entry end
		end
		entries = others
		if #entries == 0 and not summary then return nil end
	end
	local store = self:GetStore(false)
	if tooltip and tooltip.GetOwner then visibleTooltips[tooltip] = tooltip:GetOwner() end
	return entries, math.min(10, Number(store and store.maxTooltipCharacters) or 3), summary
end

function Known:GetTooltipLines(friend)
	local entries, limit, summary = self:GetTooltipEntries(friend)
	if entries then return self:FormatTooltipLines(entries, limit, summary) end
end


function Known:SpecTooltipLines(summary)
	local lines = {}
	if summary.charspecs ~= "" then
		local label = summary.rolesOnly and BFL.L.KC_CHARACTER_ROLES or BFL.L.KC_CHARACTER_SPECS
		lines[#lines + 1] = label .. ": " .. summary.charspecs
	end
	lines[#lines + 1] = BFL.L.KC_ACCOUNT_ROLES .. ": " .. summary.accountroles
	return lines
end

function Known:FormatTooltipLines(entries, count, summary)
	local limit = math.min(10, Number(count) or 3)
	local lines = { BFL.L.KC_TITLE }
	if summary then
		for _, line in ipairs(self:SpecTooltipLines(summary)) do lines[#lines + 1] = line end
	end
	for i = 1, math.min(limit, #entries) do
		local entry = entries[i]
		local name = entry.name
		if entry.isMain then name = BFL.L.KC_MAIN:format(name) end
		if entry.source == "manual" then name = BFL.L.KC_MANUAL:format(name) end
		if entry.lastSeen then
			local ok, dateText = pcall(date, "%x", entry.lastSeen)
			name = BFL.L.KC_OBSERVED:format(name, ok and dateText or "?")
		end
		lines[#lines + 1] = name
		if entry.specText then lines[#lines + 1] = entry.specText end
		local details = {}
		if entry.level then details[#details + 1] = BFL.L.LEVEL_FORMAT:format(entry.level) end
		if entry.raceName then details[#details + 1] = entry.raceName end
		if entry.className then details[#details + 1] = entry.className end
		local faction = entry.factionName
		if faction == "Alliance" then faction = FACTION_ALLIANCE or faction end
		if faction == "Horde" then faction = FACTION_HORDE or faction end
		if faction then details[#details + 1] = faction end
		if #details > 0 then lines[#lines + 1] = table.concat(details, " · ") end
		local location = entry.zone and BFL.L.KC_LAST_ZONE:format(entry.zone)
		local ruleset = entry.rulesetKey and BFL.L[entry.rulesetKey]
		if ruleset then
			local rulesetText = BFL.L.RULESET_LABEL .. " " .. ruleset
			location = location and (location .. " · " .. rulesetText) or rulesetText
		end
		if location then lines[#lines + 1] = location end
	end
	if #entries > limit then lines[#lines + 1] = BFL.L.KC_MORE:format(#entries - limit) end
	return lines
end

function Known:AddTooltipLines(tooltip, friend)
	local lines = self:GetTooltipLines(friend)
	if not lines or not tooltip or not tooltip.AddLine then return false end
	tooltip:AddLine(" ")
	for index, text in ipairs(lines) do tooltip:AddLine(text, 1, index == 1 and 0.82 or 1, index == 1 and 0 or 1, true) end
	if tooltip.GetOwner then visibleTooltips[tooltip] = tooltip:GetOwner() end
	return true
end

function Known:AddGuildTooltipLines(tooltip, fullName)
	if Active(BFL:GetModule("PreviewMode"), "IsComponentEnabled", "guild") then return false end
	return self:AddTooltipLines(tooltip, { type = "wow", name = fullName })
end

function Known:ConfirmClearAll()
	if InCombat() then return false end
	local frame = self.dialog
	if not frame then
		frame = CreateFrame("Frame", nil, UIParent, "BasicFrameTemplateWithInset")
		frame:SetSize(420, 190)
		frame:SetPoint("CENTER", UIParent, "CENTER")
		frame:SetFrameStrata("DIALOG")
		frame:SetClampedToScreen(true)
		frame.TitleText:SetText(BFL.L.KC_TITLE)
		frame.CloseButton:SetScript("OnClick", function() frame:Hide() end)
		frame.prompt = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		frame.prompt:SetPoint("TOPLEFT", 20, -36); frame.prompt:SetWidth(380); frame.prompt:SetJustifyH("LEFT")
		local save = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
		save:SetPoint("BOTTOMRIGHT", -14, 12); save:SetSize(150, 24)
		local cancel = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
		cancel:SetPoint("BOTTOMLEFT", 14, 12); cancel:SetSize(120, 24); cancel:SetText(CANCEL)
		cancel:SetScript("OnClick", function() frame:Hide() end)
		save:SetText(BFL.L.KC_FORGET)
		save:SetScript("OnClick", function()
			if InCombat() then frame:Hide(); return end
			Known:ClearAll()
		end)
		frame.prompt:SetText(BFL.L.KC_CLEAR_CONFIRM)
		frame.save = save
		self.dialog = frame
	end
	frame:Show()
	return true
end

function Known:IsEditorCurrent(session, entry)
	if not session or session.generation ~= self.editorGeneration or InCombat() or not self:CanUse()
		or self:GetStore(false) ~= session.store or self:FindOwner(session.subject) ~= session.owner then return false end
	if not entry then return true end
	local group = session.store.contacts[session.owner]
	return SafeGroup(group) and group.characters[CharacterKey(entry.name)] == entry
end

function Known:PopulateMenu(root, friend)
	if not root or not root.CreateButton or not self:CanUse() then return false end
	local owner, anchor, _, titleUID = self:FindOwner(friend)
	if not owner then return false end
	-- Keep only the verified identity and readable displayed name, never a recycled row.
	local subject = Subject(owner, anchor, friend, titleUID)
	local current = DisplayedCharacter(friend)
	local game = SafeTable(friend.gameAccountInfo) and friend.gameAccountInfo
	local className = current and ((game and PlainText(game.className)) or PlainText(friend.className))
	local privacy = BFL.StreamerMode or BFL:GetModule("StreamerMode")
	local masked = privacy and Active(privacy, "ShouldMaskFriend", friend.friendLevel)
	local label = not masked and PlainText(friend.displayName) or current
	local online = not Secret(friend.connected) and friend.connected == true
	local store, generation = self:GetStore(false), self.editorGeneration
	root:CreateButton(BFL.L.KC_TITLE, function()
		local session = { owner = owner, subject = subject, current = current, className = className, label = label, online = online,
			store = store, generation = generation }
		if not self:IsEditorCurrent(session) then return end
		local editor = BFL:GetWindow("KnownCharacterEditor")
		if editor and self:IsEditorCurrent(session) then
			self.editorGeneration = (self.editorGeneration or 0) + 1
			session.generation = self.editorGeneration
			editor:ShowContact(session)
		end
	end)
	return true
end

function Known:LinkCurrent(session)
	if not self:IsEditorCurrent(session) or not session.current then return false end
	local ok, reason, name = self:AddManual(session.subject, session.current)
	if ok and session.className then
		local entry = session.store.contacts[session.owner].characters[CharacterKey(name)]
		if not entry.className then entry.className = session.className end
	end
	return ok, reason, name
end

function Known:RegisterLegacyControls(parent, components, frames)
	local store = self:GetStore(false)
	table.insert(frames, components:CreateSpacer(parent))
	table.insert(frames, components:CreateHeader(parent, BFL.L.KC_TITLE, "KC_TITLE"))
	local observationKey = BFL.IsForever and "KC_AUTO_FOREVER" or "KC_AUTO"
	for _, info in ipairs({ { "enabled", "KC_ENABLE", "KC_DESC" }, { "observeBattleNet", observationKey, observationKey .. "_DESC" } }) do
		local key = info[1]
		table.insert(frames, components:CreateCheckbox(parent, {
			label = BFL.L[info[2]], tooltipTitle = BFL.L[info[2]], tooltipDesc = BFL.L[info[3]],
			initialValue = store and not Secret(store[key]) and store[key] == true or false,
			callback = function(value) Known:SetSetting(key, value) end,
		}))
	end
	local slider = components:CreateSlider(parent, BFL.L.KC_LIMIT, 1, 10,
		math.min(10, store and Number(store.maxTooltipCharacters) or 3), tostring,
		function(value) Known:SetSetting("maxTooltipCharacters", value) end)
	slider:SetStep(1)
	table.insert(frames, slider)
	if self.HasSpecCatalog and self:HasSpecCatalog() then
		local colors = components:CreateButton(parent, BFL.L.KC_SPEC_COLORS, function()
			if InCombat() then return end
			local editor = BFL:GetWindow("KnownCharacterEditor")
			if editor then editor:ShowColors() end
		end, BFL.L.KC_COLORS_HELP)
		colors:SetWidth(math.max(colors:GetWidth(), colors:GetFontString():GetStringWidth() + 24))
		table.insert(frames, colors)
	end
	local clear = components:CreateButton(parent, BFL.L.KC_CLEAR_ALL,
		function() Known:ConfirmClearAll() end, BFL.L.KC_CLEAR_CONFIRM)
	clear:SetWidth(math.max(clear:GetWidth(), clear:GetFontString():GetStringWidth() + 24))
	table.insert(frames, clear)
end

function Known:Initialize()
	BFL:RegisterEventCallback("PLAYER_REGEN_DISABLED", function()
		self.editorGeneration = (self.editorGeneration or 0) + 1
		local editor = BFL:GetModule("KnownCharacterEditor")
		if editor then editor:Hide() end
		if self.dialog then self.dialog:Hide() end
	end, 10)
end

return Known
