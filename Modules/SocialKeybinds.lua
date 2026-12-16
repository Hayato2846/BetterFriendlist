local _, BFL = ...

local SocialKeybinds = BFL:RegisterModule("SocialKeybinds", {})
local SOCIAL_BINDING = "TOGGLESOCIAL"
local BFL_BINDING = "BETTERFRIENDLIST_TOGGLE"
local LEGACY_MIGRATION = "2.5.6-social-keybind-v1"
local RECOVERY_DIALOG = "BFL_RECOVER_SOCIAL_KEYBIND"

local function CollectKeys(...)
	local keys, readable = {}, true
	for index = 1, select("#", ...) do
		local key = select(index, ...)
		if BFL:IsSecret(key) then
			readable = false
		elseif type(key) == "string" and key ~= "" then
			keys[#keys + 1] = key
		end
	end
	return keys, readable
end

local function GetWritableBindingSet()
	local ok, bindingSet = pcall(GetCurrentBindingSet)
	if not ok or BFL:IsSecret(bindingSet) then
		return nil
	end
	local sets = Enum and Enum.BindingSet
	if bindingSet == (sets and sets.Account or 1) or bindingSet == (sets and sets.Character or 2) then
		return bindingSet
	end
end

local function HasSavedAction(key, action)
	local savedAction = GetBindingAction(key, false)
	return not BFL:IsSecret(savedAction) and savedAction == action
end

local function GetLegacyKeys()
	local db = BetterFriendlistDB
	if db and db.socialKeybindMigrated and db.socialKeybindMigrationVersion == LEGACY_MIGRATION then
		local keys = db.socialKeybindMigratedKeys
		return type(keys) == "table" and keys or nil
	end
end

local function ForgetLegacyKeys(keys)
	local legacy = GetLegacyKeys()
	if not legacy then
		return
	end
	for index = #legacy, 1, -1 do
		for _, key in ipairs(keys) do
			if legacy[index] == key then
				table.remove(legacy, index)
				break
			end
		end
	end
	if #legacy == 0 then
		BetterFriendlistDB.socialKeybindMigratedKeys = nil
		BetterFriendlistDB.socialKeybindMigrated = nil
		BetterFriendlistDB.socialKeybindMigrationVersion = nil
	end
end

function SocialKeybinds:RefreshOverride()
	if not self.ready or self.updatingBindings or not (GetBindingKey and SetOverrideBinding and ClearOverrideBindings) then
		return
	end
	if InCombatLockdown() then
		self.pendingOverride = true
		return
	end

	self.updatingBindings = true
	if self.owner then
		ClearOverrideBindings(self.owner)
	else
		self.owner = CreateFrame("Frame")
	end
	local keys = CollectKeys(GetBindingKey(SOCIAL_BINDING))
	for _, key in ipairs(keys) do
		SetOverrideBinding(self.owner, BFL.IsClassic, key, BFL_BINDING)
	end
	self.pendingOverride = nil
	self.updatingBindings = nil
end

function SocialKeybinds:MoveKeys(keys, sourceAction, bindingSet)
	if self.updatingBindings or InCombatLockdown() or GetWritableBindingSet() ~= bindingSet then
		return false
	end
	-- Recheck the whole selection before writing. A binding can change while a notice is open.
	for _, key in ipairs(keys) do
		if not HasSavedAction(key, sourceAction) then
			return false
		end
	end

	self.updatingBindings = true
	local moved = 0
	for _, key in ipairs(keys) do
		local ok, written = pcall(SetBinding, key, SOCIAL_BINDING)
		if not ok or BFL:IsSecret(written) or not written then
			break
		end
		moved = moved + 1
	end

	local saved = false
	if moved == #keys then
		local ok, result = pcall(SaveBindings, bindingSet)
		saved = ok and not BFL:IsSecret(result) and result ~= false
	end
	if saved then
		ForgetLegacyKeys(keys)
	else
		for index = 1, moved do
			pcall(SetBinding, keys[index], sourceAction ~= "" and sourceAction or nil)
		end
	end
	self.updatingBindings = nil
	return saved
end

function SocialKeybinds:RecoverConfirmedKeys()
	local request = self.confirmedRecovery
	if not request or InCombatLockdown() then
		return
	end
	self.confirmedRecovery = nil

	local socialKeys, readable = CollectKeys(GetBindingKey(SOCIAL_BINDING))
	if readable and #socialKeys == 0 then
		self:MoveKeys(request.keys, "", request.bindingSet)
	end
	self:RefreshOverride()
end

function SocialKeybinds:OfferRecovery(bindingSet)
	local legacy = GetLegacyKeys()
	local text = BFL.L and BFL.L.KEYBIND_SOCIAL_RECOVERY
	if not (legacy and text and StaticPopupDialogs and StaticPopup_Show) then
		return
	end

	local keys, labels = {}, {}
	for _, key in ipairs(legacy) do
		if type(key) == "string" and key ~= "" and HasSavedAction(key, "") then
			keys[#keys + 1] = key
			labels[#labels + 1] = GetBindingText and GetBindingText(key) or key
		end
	end
	if #keys == 0 then
		return
	end

	StaticPopupDialogs[RECOVERY_DIALOG] = {
		text = text,
		button1 = YES,
		button2 = NO,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		OnAccept = function(_, request)
			self.confirmedRecovery = request
			self:RecoverConfirmedKeys()
		end,
		OnCancel = function(_, request, reason)
			if reason == "clicked" and GetWritableBindingSet() == request.bindingSet then
				ForgetLegacyKeys(request.keys)
			end
		end,
	}
	StaticPopup_Show(RECOVERY_DIALOG, table.concat(labels, ", "), nil, { keys = keys, bindingSet = bindingSet })
end

function SocialKeybinds:CheckSavedBindings()
	if not (GetBindingKey and GetBindingAction and GetCurrentBindingSet and SetBinding and SaveBindings) then
		return
	end
	local bindingSet = GetWritableBindingSet()
	if not bindingSet then
		return
	end

	local oldKeys, readable = CollectKeys(GetBindingKey(BFL_BINDING))
	if not readable then
		return
	end
	if #oldKeys > 0 then
		self:MoveKeys(oldKeys, BFL_BINDING, bindingSet)
		return
	end
	local socialKeys, socialReadable = CollectKeys(GetBindingKey(SOCIAL_BINDING))
	if socialReadable and #socialKeys == 0 then
		self:OfferRecovery(bindingSet)
	end
end

function SocialKeybinds:OnEnteringWorld()
	if self.worldStarted then
		return
	end
	self.worldStarted = true
	-- Let native world-entry handlers, including Forever's protected Group Finder, finish first.
	C_Timer.After(0, function()
		self.ready = true
		if InCombatLockdown() then
			self.pendingMigration = true
		else
			self:CheckSavedBindings()
		end
		self:RefreshOverride()
	end)
end

function SocialKeybinds:OnCombatEnded()
	if self.pendingMigration then
		self.pendingMigration = nil
		self:CheckSavedBindings()
	end
	self:RecoverConfirmedKeys()
	if self.pendingOverride then
		self:RefreshOverride()
	end
end
