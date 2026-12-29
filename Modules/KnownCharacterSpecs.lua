-- Manual choices belong to a linked character. Catalogs contain only localized
-- client metadata. Never inspect a unit or infer a friend's active specialization.
local _, BFL = ...
local Known = BFL:GetModule("KnownCharacters")
local classes, byToken, catalogs
local roleOrder = { "TANK", "HEALER", "DAMAGER" }
local function RoleName(role)
	if role == "TANK" then return TANK or BFL.L.KC_TANK end
	if role == "HEALER" then return HEALER or BFL.L.KC_HEALER end
	if role == "DAMAGER" then return DAMAGER or BFL.L.KC_DAMAGE end
end

local function ValidID(value)
	return not BFL:IsSecret(value) and type(value) == "number" and value > 0 and value <= 65535 and value % 1 == 0
end

local function SafeTable(value)
	return not BFL:IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local function SafeLabel(value)
	return not BFL:IsSecret(value) and type(value) == "string" and #value > 0 and #value <= 128 and not value:find("[|%c]")
end

local function Hex(value)
	return not BFL:IsSecret(value) and type(value) == "string" and value:match("^%x%x%x%x%x%x$") or nil
end

-- Keep saved IDs across locale changes and missing APIs. Resolve them against
-- this client's class and role catalog before displaying anything.
function Known:CopySpecChoices(target, source)
	if ValidID(source.specClass) then target.specClass = source.specClass end
	if not SafeTable(source.specs) then return end
	local selected, scanned = {}, 0
	for id, enabled in pairs(source.specs) do
		scanned = scanned + 1
		if scanned > 8 then break end
		if not BFL:IsSecret(id) and not BFL:IsSecret(enabled) and enabled == true
			and ((target.specClass and ValidID(id)) or RoleName(id)) then selected[id] = true end
	end
	if next(selected) then
		target.specs = selected
		if ValidID(source.preferredSpec) and selected[source.preferredSpec] then
			target.preferredSpec = source.preferredSpec
		end
	end
end

function Known:SanitizeSpecColors(store)
	if not SafeTable(store.specColors) then store.specColors = nil; return end
	local colors, scanned = {}, 0
	for id, value in pairs(store.specColors) do
		scanned = scanned + 1
		if scanned > 128 then break end
		if ValidID(id) then colors[id] = Hex(value) end
	end
	store.specColors = next(colors) and colors or nil
end

local function Classes()
	if classes then return classes end
	local list, tokens = {}, {}
	for _, id in ipairs(BFL.ClassUtils:GetAvailableClassIDs() or {}) do
		local token = BFL.ClassUtils:GetClassFileFromClassID(id)
		local name = token and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token]
		if not SafeLabel(name) and type(GetClassInfo) == "function" then
			local ok, label = pcall(GetClassInfo, id)
			if ok then name = label end
		end
		if token and SafeLabel(name) then
			local info = { id = id, name = name, classFile = token }
			list[#list + 1], tokens[token] = info, info
		end
	end
	table.sort(list, function(a, b) return a.name < b.name end)
	if #list > 0 then classes, byToken, catalogs = list, tokens, {} end
	return list
end

local function ResolveClass(entry)
	Classes()
	if not byToken then return end
	local observed = byToken[BFL.ClassUtils:GetClassFileFromClassName(entry.className)]
	if observed then return observed, true end
	return byToken[BFL.ClassUtils:GetClassFileFromClassID(entry.specClass)]
end

local function HasSpecs()
	-- Forever exposes Mainline spec APIs, but its classes use talent trees.
	if BFL.IsForever or BFL.IsClassicEra or BFL.IsTBCClassic then return false end
	return type(GetSpecializationInfoForClassID) == "function"
		and type(C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID
			or GetNumSpecializationsForClassID) == "function"
end

local function Choices(class)
	if class and HasSpecs() then
		if catalogs[class.id] then return catalogs[class.id] end
		local countAPI = C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID
			or GetNumSpecializationsForClassID
		local ok, count = pcall(countAPI, class.id)
		if ok and ValidID(count) and count <= 8 then
			local specs = {}
			for slot = 1, count do
				local success, id, label, _, icon, role = pcall(GetSpecializationInfoForClassID, class.id, slot)
				if success and ValidID(id) and SafeLabel(label) and not BFL:IsSecret(role) and RoleName(role) then
					specs[#specs + 1] = { id = id, label = label, role = role,
						icon = not BFL:IsSecret(icon) and type(icon) == "number" and icon > 0 and icon or nil }
				end
			end
			if #specs > 0 then
				if #specs == count then catalogs[class.id] = specs end
				return specs
			end
		end
	end
	if HasSpecs() then
		-- A temporarily empty class catalog must not create orphaned role choices.
		return {}
	end
	local roles = {}
	for i, role in ipairs(roleOrder) do roles[i] = { id = role, label = RoleName(role), role = role } end
	return roles
end

local function Color(store, class, choice)
	local hex = store.specColors and Hex(store.specColors[choice.id])
	return hex or (class and BFL.ClassUtils:GetClassColorHex(class):sub(3)) or "ffffff"
end

local function ByClassAndSlot(left, right) return left.order < right.order end

local function Label(store, class, choice)
	return "|cff" .. Color(store, class, choice) .. choice.label .. "|r"
end

-- Enrich only the disposable copies used for this tooltip or table projection.
function Known:GetSpecSummary(friend, entries)
	if not self:CanUse() then return nil end
	local store = self:GetStore(false)
	if not next(store.contacts) then return end
	entries = entries or self:GetEntries(friend)
	local current, account, seen, roles
	for _, entry in ipairs(entries) do
		if entry.specClass or entry.specs then
			local class = ResolveClass(entry)
			if class then entry.className = class.name end
			-- A later observation may correct the class. Only specs depend on it.
			if entry.specs and (not entry.specClass or (class and entry.specClass == class.id) or not HasSpecs()) then
				local labels = {}
				for slot, choice in ipairs(Choices(class)) do
					if entry.specs[choice.id] then
						if not account then
							account, seen, roles = {}, {}, {}
							current = self:DisplayedSpecCharacter(friend)
						end
						local label = Label(store, class, choice)
						if entry.preferredSpec == choice.id then
							table.insert(labels, 1, "|TInterface\\AddOns\\BetterFriendlist\\Icons\\star:13:13|t " .. label)
						else
							labels[#labels + 1] = label
						end
						roles[choice.role] = true
						if not seen[choice.id] then
							seen[choice.id] = true
							-- Account sorting stays stable when another character logs in.
							account[#account + 1] = { order = (class and class.id or 0) * 10 + slot, label = label }
						end
					end
				end
				if #labels > 0 then entry.specText = table.concat(labels, ", ") end
			end
		end
	end
	if not account then return end
	table.sort(account, ByClassAndSlot)
	for i, value in ipairs(account) do account[i] = value.label end
	local roleNames, character = {}, ""
	for _, role in ipairs(roleOrder) do
		if roles[role] then roleNames[#roleNames + 1] = RoleName(role) end
	end
	if current then
		for _, entry in ipairs(entries) do
			if entry.name:lower() == current then character = entry.specText or ""; break end
		end
	end
	return { rolesOnly = not HasSpecs(), charspecs = character, accountspecs = table.concat(account, ", "), accountroles = table.concat(roleNames, ", ") }
end

function Known:RefreshSpecViews()
	local tableView = BFL:GetModule("TableView")
	if not tableView or not tableView:IsActive() or not tableView:UsesSpecColumns() then return end
	local friends = BFL:GetModule("FriendsList")
	if friends then
		friends.lastBuildSignature = nil
		friends.forceLayoutRebuild = true
		BFL:ScheduleFriendsListRefresh("character-specs")
	end
end

function Known:PickSpecColor(class, choice)
	local store = self:GetStore(true)
	if not store or not BFL.ShowColorPicker or InCombatLockdown() then return end
	self:SanitizeSpecColors(store)
	local old = store.specColors and store.specColors[choice.id]
	local hex = Color(store, class, choice)
	local function Set(value)
		if Known:GetStore(false) ~= store then return end
		store.specColors = store.specColors or {}
		store.specColors[choice.id] = value
		if not next(store.specColors) then store.specColors = nil end
		Known:RefreshSpecViews()
		local editor = BFL:GetModule("KnownCharacterEditor")
		if editor and editor.RefreshColors then editor:RefreshColors() end
	end
	local function Channel(pos) return tonumber(hex:sub(pos, pos + 1), 16) / 255 end
	local function Byte(value) return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5) end
	BFL.ShowColorPicker(Channel(1), Channel(3), Channel(5), nil, function(r, g, b)
		Set(string.format("%02x%02x%02x", Byte(r), Byte(g), Byte(b)))
	end, function() Set(old) end)
end

function Known:ResetSpecColors(class)
	local store = self:GetStore(false)
	if not store or not store.specColors or InCombatLockdown() then return end
	for _, choice in ipairs(Choices(class)) do store.specColors[choice.id] = nil end
	if not next(store.specColors) then store.specColors = nil end
	self:RefreshSpecViews()
end

function Known:GetSpecColor(class, choice)
	return Color(self:GetStore(false) or {}, class, choice)
end

function Known:GetClasses() return Classes() end
function Known:GetSpecClass(entry) return ResolveClass(entry) end
function Known:GetSpecChoices(class) return Choices(class) end
function Known:HasSpecCatalog() return HasSpecs() end
function Known:GetRoleName(role) return RoleName(role) end

function Known:SetSpecClass(session, entry, info, confirmed)
	if not entry or not self:IsEditorCurrent(session, entry) then return false end
	local class, observed = ResolveClass(entry)
	if observed or not info or not byToken or byToken[info.classFile] ~= info then return false end
	if class == info then return true end
	if HasSpecs() then
		if entry.specs and not confirmed then return false end
		entry.specs, entry.preferredSpec = nil, nil
	end
	entry.specClass = info.id
	self:RefreshSpecViews()
	return true
end

-- A star also selects its spec. Clearing the star keeps the checkmark.
function Known:ToggleSpec(session, entry, choice, prefer)
	if not entry or not self:IsEditorCurrent(session, entry) or not choice then return false end
	local class = ResolveClass(entry)
	local valid = false
	for _, candidate in ipairs(Choices(class)) do
		if candidate.id == choice.id then valid = true; break end
	end
	if not valid or (prefer and type(choice.id) ~= "number") then return false end
	if entry.specClass and (not class or entry.specClass ~= class.id) and HasSpecs() then
		entry.specs, entry.preferredSpec = nil, nil
	end
	entry.specClass = class and class.id
	entry.specs = entry.specs or {}
	if prefer then
		entry.specs[choice.id] = true
		if entry.preferredSpec == choice.id then entry.preferredSpec = nil else entry.preferredSpec = choice.id end
	elseif entry.specs[choice.id] then
		entry.specs[choice.id] = nil
		if entry.preferredSpec == choice.id then entry.preferredSpec = nil end
		if not next(entry.specs) then entry.specs = nil end
	else
		entry.specs[choice.id] = true
	end
	self:RefreshSpecViews()
	return true
end
