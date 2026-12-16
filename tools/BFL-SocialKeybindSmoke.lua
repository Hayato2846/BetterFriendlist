-- Exercise the upgrade and runtime behavior with account and character binding sets.
local repo = assert(arg[1], "repository root is required")
local path = repo .. "/Modules/SocialKeybinds.lua"
local social, legacy, other = "TOGGLESOCIAL", "BETTERFRIENDLIST_TOGGLE", "JUMP"

local function NewContext(options)
	local state = {
		bindings = options.bindings or {},
		bindingSet = options.bindingSet or 1,
		combat = options.combat,
		overrides = {},
		writes = 0,
		saves = 0,
	}
	local bfl = { IsClassic = options.classic == true, L = { KEYBIND_SOCIAL_RECOVERY = "Restore %s?" } }
	function bfl:RegisterModule(_, module)
		state.module = module
		return module
	end
	function bfl:IsSecret(value)
		return type(value) == "table" and value.secret == true
	end

	local owner = {}
	local dialogs = {}
	local env = setmetatable({
		C_Timer = { After = function(_, callback) state.timer = callback end },
		InCombatLockdown = function() return state.combat end,
		GetBindingKey = function(action)
			local keys = {}
			for key, savedAction in pairs(state.bindings) do
				if savedAction == action then
					keys[#keys + 1] = key
				end
			end
			table.sort(keys)
			return table.unpack(keys)
		end,
		GetBindingAction = function(key, checkOverride)
			return checkOverride and state.overrides[key] or state.bindings[key] or ""
		end,
		GetCurrentBindingSet = function() return state.bindingSet end,
		SetBinding = function(key, action)
			assert(not state.combat, "Saved bindings cannot change in combat")
			if state.rejectKey == key then
				return false
			end
			state.writes = state.writes + 1
			state.bindings[key] = action
			state.module:RefreshOverride()
			return true
		end,
		SaveBindings = function(bindingSet)
			assert(not state.combat and bindingSet == state.bindingSet)
			state.saves = state.saves + 1
			if state.rejectSave then
				return false
			end
		end,
		CreateFrame = function(frameType)
			assert(frameType == "Frame")
			return owner
		end,
		ClearOverrideBindings = function(frame)
			assert(frame == owner and not state.combat)
			state.overrides = {}
			state.module:RefreshOverride()
		end,
		SetOverrideBinding = function(frame, priority, key, action)
			assert(frame == owner and not state.combat and priority == bfl.IsClassic)
			assert(type(key) == "string" and key ~= "" and action == legacy)
			state.overrides[key] = action
		end,
		StaticPopupDialogs = dialogs,
		StaticPopup_Show = function(name, displayKeys, _, request)
			assert(not state.combat and #displayKeys > 0)
			state.popup = dialogs[name]
			state.request = request
		end,
	}, { __index = _G })

	if options.history then
		env.BetterFriendlistDB = {
			socialKeybindMigrated = true,
			socialKeybindMigrationVersion = "2.5.6-social-keybind-v1",
			socialKeybindMigratedKeys = options.history,
		}
	end
	state.db = env.BetterFriendlistDB
	assert(loadfile(path, "t", env))("BetterFriendlist", bfl)
	state.module:RefreshOverride()
	assert(next(state.overrides) == nil, "Binding events before world entry must wait")
	state.module:OnEnteringWorld()
	assert(next(state.overrides) == nil, "Native world-entry handlers must finish before the override is installed")
	return state
end

for _, classic in ipairs({ false, true }) do
	local state = NewContext({ classic = classic, bindings = { O = social, ["SHIFT-O"] = social } })
	state.timer()
	assert(state.overrides.O == legacy and state.overrides["SHIFT-O"] == legacy)
	assert(state.saves == 0 and state.writes == 0, "A configured Social binding needs no migration")
	state.combat = true
	state.bindings = { P = social, PAD4 = social }
	state.module:RefreshOverride()
	assert(state.overrides.O and not state.overrides.P, "The existing override stays in place during combat")
	state.combat = false
	state.module:OnCombatEnded()
	assert(state.overrides.P and state.overrides.PAD4 and not state.overrides.O)
	state.bindings = {}
	state.module:RefreshOverride()
	assert(next(state.overrides) == nil, "Unbinding Social clears its runtime overrides")
	assert(state.saves == 0 and state.writes == 0, "Runtime updates do not write the saved set")
end

for _, bindingSet in ipairs({ 1, 2 }) do
	local state = NewContext({
		bindings = { O = legacy, ["SHIFT-O"] = legacy, P = social, J = other },
		bindingSet = bindingSet,
		history = { "O" },
		combat = true,
	})
	state.timer()
	assert(state.writes == 0 and state.saves == 0 and next(state.overrides) == nil)
	state.combat = false
	state.module:OnCombatEnded()
	assert(state.bindings.O == social and state.bindings["SHIFT-O"] == social and state.bindings.P == social)
	assert(state.bindings.J == other and state.overrides.O == legacy and state.saves == 1)
	assert(not state.db.socialKeybindMigrated, "Migrated keys are removed from the legacy recovery data")
	state.module:OnEnteringWorld()
	state.module:RefreshOverride()
	assert(state.saves == 1, "The successful migration saves the active set once")
end

for _, failure in ipairs({ { key = "Z" }, { save = true } }) do
	local state = NewContext({ bindings = { A = legacy, Z = legacy, P = social }, history = { "A", "Z" } })
	state.rejectKey, state.rejectSave = failure.key, failure.save
	state.timer()
	assert(state.bindings.A == legacy and state.bindings.Z == legacy and state.bindings.P == social)
	assert(#state.db.socialKeybindMigratedKeys == 2, "A failed write or save must retain the recovery record")
end

for _, bindingSet in ipairs({ 0, 3, { secret = true } }) do
	local state = NewContext({ bindings = { O = legacy }, bindingSet = bindingSet })
	state.timer()
	assert(state.saves == 0 and state.writes == 0 and state.bindings.O == legacy)
end

local state = NewContext({ bindings = { J = other }, history = { "O", "J" } })
state.timer()
assert(state.popup and state.request.keys[1] == "O" and #state.request.keys == 1)
assert(state.saves == 0 and state.writes == 0, "A free key in old history needs consent")
state.combat = true
state.popup.OnAccept(nil, state.request)
assert(state.saves == 0 and state.writes == 0)
state.combat = false
state.module:OnCombatEnded()
assert(state.bindings.O == social and state.bindings.J == other and state.overrides.O == legacy)
assert(state.saves == 1 and #state.db.socialKeybindMigratedKeys == 1)

state = NewContext({ history = { "O" } })
state.timer()
state.bindings.O = other
state.popup.OnAccept(nil, state.request)
assert(state.bindings.O == other and state.saves == 0 and state.db.socialKeybindMigrated)

state = NewContext({ history = { "O" } })
state.timer()
state.bindingSet = 2
state.popup.OnAccept(nil, state.request)
assert(state.writes == 0 and state.saves == 0 and state.db.socialKeybindMigrated)

state = NewContext({ history = { "O" } })
state.timer()
state.popup.OnCancel(nil, state.request, "clicked")
assert(state.writes == 0 and state.saves == 0 and not state.db.socialKeybindMigrated)

state = NewContext({ history = { "O" }, bindings = { P = social, O = other } })
state.timer()
assert(not state.popup and state.bindings.O == other and state.saves == 0)

local bindingsFile = assert(io.open(repo .. "/Bindings.xml", "r"))
local xml = bindingsFile:read("*a")
bindingsFile:close()
assert(xml:match('<Binding name="BETTERFRIENDLIST_TOGGLE" [^>]-hidden="true"[^>]*>'))
io.write("Social keybind migration, conflict handling and runtime override checks passed\n")
