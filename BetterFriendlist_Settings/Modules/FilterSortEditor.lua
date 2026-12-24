local _, BFL = ...
local Registry = BFL:GetModule("FilterSortRegistry")
local AddUnique, BFL_ICON_PREFIX, BUILTIN_QUICK_FILTER_MAP, ChainContainsField, DeepCopy, EvaluateAST,
	FILTER_FIELDS, FILTER_FIELD_MAP, GetLocale, NormalizeGroup, NormalizeIconRef, NormalizeLocationSortID,
	NormalizeSorterChain, OPERATORS_BY_TYPE, SORT_FIELDS, SafeString, GetFilterPreset, SupportsFilterRules,
	ReadableFilterTable, FILTER_OPERATORS = BFL.FilterSortEditorSources()
BFL.FilterSortEditorSources = nil

function Registry:SetQuickFilterVisibility(id, visible)
	local db = self:EnsureDB()
	if not db or not self:ResolveQuickFilter(id, false) then
		return
	end
	db.quickFilterVisibility[id] = visible and true or false
	self:InvalidateCaches()
	self:NormalizeCurrentSelections()
	if BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end
end

function Registry:SetSorterVisibility(id, visible)
	local db = self:EnsureDB()
	if not db or not self:ResolveSorter(id, false, self.FALLBACK_PRIMARY_SORT) then
		return
	end
	db.sorterVisibility[id] = visible and true or false
	self:InvalidateCaches()
	self:NormalizeCurrentSelections()
	if BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end
end

function Registry:EvaluateSettingsFilterAST(ast, friend)
	return EvaluateAST(ast, friend)
end

function Registry:CreateSettingsSortPlan(chain, secondaryID, tertiaryID)
	local plan = self:CreateSortPlan("none", secondaryID, false, tertiaryID)
	plan.primary = { chain = NormalizeSorterChain(chain) }
	plan.primaryContainsFavorite = ChainContainsField(plan.primary.chain, "favorite")
	return plan
end

function Registry:GetFilterFieldCatalog()
	local fields = {}
	for _, field in ipairs(FILTER_FIELDS) do
		if field.id ~= "invitable" or BFL.IsMainline then fields[#fields + 1] = DeepCopy(field) end
	end
	return fields
end

function Registry:GetSortFieldCatalog()
	local fields = {}
	for _, field in ipairs(SORT_FIELDS) do
		if field.id == NormalizeLocationSortID(field.id) then
			fields[#fields + 1] = DeepCopy(field)
		end
	end
	return fields
end

function Registry:GetOperatorsForField(fieldId)
	if fieldId == "preset" then return { "is", "isnot" } end
	local field = FILTER_FIELD_MAP[fieldId]
	if not field then
		return { "is" }
	end
	return DeepCopy(OPERATORS_BY_TYPE[field.type] or OPERATORS_BY_TYPE.string)
end

local function NewCustomFilterAST()
	return {
		type = "group",
		op = "AND",
		children = {
			{
				type = "condition",
				field = "online",
				op = "is",
				value = true,
			},
		},
	}
end

local function GetBuiltinFilterAST(id)
	if id == "all" then
		return { type = "group", op = "AND", children = {} }
	elseif id == "online" then
		return { type = "group", op = "AND", children = { { type = "condition", field = "online", op = "is", value = true } } }
	elseif id == "invitable" then
		return { type = "group", op = "AND", children = { { type = "condition", field = "invitable", op = "is", value = true } } }
	elseif id == "offline" then
		return { type = "group", op = "AND", children = { { type = "condition", field = "online", op = "is", value = false } } }
	elseif id == "bnet" then
		return { type = "group", op = "AND", children = { { type = "condition", field = "type", op = "is", value = "bnet" } } }
	elseif GetFilterPreset(id) then
		return { type = "group", op = "AND", children = { { type = "condition", field = "preset", op = "is", value = id } } }
	elseif id == "hideafk" then
		return {
			type = "group",
			op = "AND",
			children = {
				{ type = "condition", field = "afk", op = "is", value = false },
				{ type = "condition", field = "dnd", op = "is", value = false },
			},
		}
	end
	return NewCustomFilterAST()
end

local function GetFilterTemplateAST(template, db)
	if template and template.isCustom and db and db.customQuickFilters[template.id] then
		return DeepCopy(db.customQuickFilters[template.id].ast)
	end
	if template and BUILTIN_QUICK_FILTER_MAP[template.id] then
		return GetBuiltinFilterAST(template.id)
	end
	return NewCustomFilterAST()
end

function Registry:GetSettingsTemplateRules(kind, templateId)
	if kind == "sorter" then
		local template = templateId and self:ResolveSorter(templateId, false, self.FALLBACK_PRIMARY_SORT)
		return nil, NormalizeSorterChain(template and template.chain)
	end
	local template = templateId and self:ResolveQuickFilter(templateId, false)
	return NormalizeGroup(GetFilterTemplateAST(template, self:EnsureDB()))
end

function Registry:CreateCustomQuickFilter(templateId)
	local db = self:EnsureDB()
	if not db then
		return nil
	end
	local nextId = tonumber(db.nextCustomQuickFilterId) or 1
	local id = "custom_filter_" .. tostring(nextId)
	db.nextCustomQuickFilterId = nextId + 1

	local template = templateId and self:ResolveQuickFilter(templateId, false) or nil
	local name = GetLocale("FILTER_BUILDER_NEW_FILTER", "Custom Filter")
	local icon = BFL_ICON_PREFIX .. "filter-all"
	if template and template.isCustom and db.customQuickFilters[template.id] then
		name = template.name
		icon = template.icon
	elseif template and BUILTIN_QUICK_FILTER_MAP[template.id] then
		name = template.name .. " " .. GetLocale("FILTER_BUILDER_COPY_SUFFIX", "Copy")
		icon = template.icon
	end

	db.customQuickFilters[id] = {
		id = id,
		name = name,
		icon = icon,
		ast = NormalizeGroup(GetFilterTemplateAST(template, db)),
	}
	AddUnique(db.quickFilterOrder, id)
	self:InvalidateCaches()
	return id
end

-- The editor owns unfinished values. Never let normalization silently cut a
-- branch off an oversized tree or turn a missing condition into "all".
local function CheckDraftNode(node, depth, remaining)
	if remaining < 1 or depth > Registry.MAX_FILTER_DEPTH or not ReadableFilterTable(node) then return nil end
	remaining = remaining - 1
	if node.type == "condition" then
		-- Older built-in copies can use operators no longer offered by a
		-- field's dropdown, for example "client notin" on In Game.
		if not FILTER_FIELD_MAP[node.field] or not FILTER_OPERATORS[node.op] then return nil end
		if node.field == "preset" and node.op ~= "is" and node.op ~= "isnot" then return nil end
		return remaining
	end
	if node.type ~= "group" or (node.op ~= "AND" and node.op ~= "OR") or not ReadableFilterTable(node.children) then
		return nil
	end
	for _, child in ipairs(node.children) do
		remaining = CheckDraftNode(child, depth + 1, remaining)
		if not remaining then return nil end
	end
	return remaining
end

local function CanUseDraft(ast)
	return CheckDraftNode(ast, 1, Registry.MAX_FILTER_NODES) and SupportsFilterRules(ast, 1)
end

local function RefreshFilterViews(smartChanged, activeChanged, textAlreadyScheduled)
	if smartChanged then
		local list = BFL:GetModule("FriendsList")
		if list then list.lastBuildSignature, list.lastBuildInputs = nil, nil end
	end
	if activeChanged or smartChanged then
		local broker = BFL:GetModule("Broker")
		if not textAlreadyScheduled and broker and broker.ScheduleBrokerTextUpdate then broker:ScheduleBrokerTextUpdate() end
		if broker and broker.ScheduleObservedTooltipRefresh then broker:ScheduleObservedTooltipRefresh() end
	end
	if BFL.ForceRefreshFriendsList then BFL:ForceRefreshFriendsList() end
end

function Registry:SaveQuickFilterDraft(id, draft)
	if not self:AreBuilderFeaturesEnabled() or type(draft) ~= "table" or type(draft.name) ~= "string"
		or type(draft.visible) ~= "boolean" or (draft.smartGroup ~= nil and type(draft.smartGroup) ~= "boolean")
		or not CanUseDraft(draft.ast) then return nil end
	local name = SafeString(draft.name):match("^%s*(.-)%s*$")
	if name == "" then return nil end
	local db = self:EnsureDB()
	local previous = id and db.customQuickFilters[id]
	if id ~= nil and (type(id) ~= "string" or BUILTIN_QUICK_FILTER_MAP[id] or not previous) then return nil end

	local nextId
	if not previous then
		nextId = tonumber(db.nextCustomQuickFilterId) or 1
		if nextId < 1 or nextId % 1 ~= 0 or nextId + 1 <= nextId then nextId = 1 end
		repeat
			id = "custom_filter_" .. tostring(nextId)
			nextId = nextId + 1
		until not db.customQuickFilters[id]
	end
	if draft.smartGroup and not self:IsValidSmartGroupFilter(id, draft) then return nil end
	local entry = {
		id = id,
		name = name,
		smartGroup = draft.smartGroup or nil,
		icon = NormalizeIconRef(draft.icon) or (previous and previous.icon) or BFL_ICON_PREFIX .. "filter-all",
		ast = NormalizeGroup(draft.ast),
	}
	-- Publish the complete definition and visibility before notifying any consumer.
	db.customQuickFilters[id] = entry
	db.quickFilterVisibility[id] = draft.visible
	if nextId then
		db.nextCustomQuickFilterId = nextId
		AddUnique(db.quickFilterOrder, id)
	end
	self:InvalidateCaches()
	local active = db.quickFilter == id
	if active and not draft.visible then self:NormalizeCurrentSelections() end
	-- Hiding an active filter already schedules the broker text via normalization.
	RefreshFilterViews(entry.smartGroup or (previous and previous.smartGroup), active, active and not draft.visible)
	return id
end

function Registry:UpdateCustomQuickFilter(id, patch)
	local db = self:EnsureDB()
	if not db or not db.customQuickFilters[id] or type(patch) ~= "table" then
		return false
	end
	local filter = db.customQuickFilters[id]
	local wasSmart, smart = filter.smartGroup, filter.smartGroup
	if patch.smartGroup ~= nil then
		if type(patch.smartGroup) ~= "boolean" then return false end
		smart = patch.smartGroup or nil
	end
	if smart then
		local proposed = { name = patch.name or filter.name, ast = patch.ast or filter.ast }
		if not self:IsValidSmartGroupFilter(id, proposed) or not SupportsFilterRules(proposed.ast, 1) then return false end
	end
	filter.smartGroup = smart
	if patch.name ~= nil then
		filter.name = SafeString(patch.name)
		if filter.name == "" then
			filter.name = GetLocale("FILTER_BUILDER_NEW_FILTER", "Custom Filter")
		end
	end
	if patch.icon ~= nil then
		filter.icon = NormalizeIconRef(patch.icon) or filter.icon
	end
	if patch.ast ~= nil then
		filter.ast = NormalizeGroup(patch.ast)
	end
	self:InvalidateCaches()
	if smart or wasSmart then
		RefreshFilterViews(true, db.quickFilter == id)
	elseif patch.ast ~= nil and db.quickFilter == id then
		local broker = BFL:GetModule("Broker")
		if broker and broker.ScheduleBrokerTextUpdate then broker:ScheduleBrokerTextUpdate() end
		if broker and broker.ScheduleObservedTooltipRefresh then broker:ScheduleObservedTooltipRefresh() end
	end
	return true
end

function Registry:DeleteCustomQuickFilter(id)
	local db = self:EnsureDB()
	if not db or not db.customQuickFilters[id] then
		return false
	end
	local active, smart = db.quickFilter == id, db.customQuickFilters[id].smartGroup
	db.customQuickFilters[id] = nil
	db.quickFilterVisibility[id] = nil
	self:RemoveFromOrder(db.quickFilterOrder, id)
	self:InvalidateCaches()
	-- Even a disabled Smart Group can have saved position and appearance.
	local groups = BFL:GetModule("Groups")
	if groups and groups.RemoveSmartGroupState then groups:RemoveSmartGroupState(id) end
	self:NormalizeCurrentSelections()
	if smart or active then RefreshFilterViews(smart, active, active) end
	return true
end

function Registry:CreateCustomSorter(templateId)
	local db = self:EnsureDB()
	if not db then
		return nil
	end
	local nextId = tonumber(db.nextCustomSorterId) or 1
	local id = "custom_sorter_" .. tostring(nextId)
	db.nextCustomSorterId = nextId + 1

	local template = templateId and self:ResolveSorter(templateId, false, self.FALLBACK_PRIMARY_SORT) or nil
	db.customSorters[id] = {
		id = id,
		name = template and (template.name .. " " .. GetLocale("FILTER_BUILDER_COPY_SUFFIX", "Copy"))
			or GetLocale("FILTER_BUILDER_NEW_SORTER", "Custom Sorter"),
		icon = (template and template.icon) or BFL_ICON_PREFIX .. "sliders",
		chain = NormalizeSorterChain(template and template.chain or nil),
	}
	AddUnique(db.sorterOrder, id)
	self:InvalidateCaches()
	return id
end

function Registry:UpdateCustomSorter(id, patch)
	local db = self:EnsureDB()
	if not db or not db.customSorters[id] or type(patch) ~= "table" then
		return false
	end
	local sorter = db.customSorters[id]
	if patch.name ~= nil then
		sorter.name = SafeString(patch.name)
		if sorter.name == "" then
			sorter.name = GetLocale("FILTER_BUILDER_NEW_SORTER", "Custom Sorter")
		end
	end
	if patch.icon ~= nil then
		sorter.icon = NormalizeIconRef(patch.icon) or sorter.icon
	end
	if patch.chain ~= nil then
		sorter.chain = NormalizeSorterChain(patch.chain)
	end
	self:InvalidateCaches()
	return true
end

function Registry:DeleteCustomSorter(id)
	local db = self:EnsureDB()
	if not db or not db.customSorters[id] then
		return false
	end
	db.customSorters[id] = nil
	db.sorterVisibility[id] = nil
	self:RemoveFromOrder(db.sorterOrder, id)
	self:InvalidateCaches()
	self:NormalizeCurrentSelections()
	return true
end

local function MoveInOrder(orderList, id, delta)
	if type(orderList) ~= "table" then
		return false
	end
	local index
	for i, value in ipairs(orderList) do
		if value == id then
			index = i
			break
		end
	end
	if not index then
		return false
	end
	local target = index + delta
	if target < 1 or target > #orderList then
		return false
	end
	orderList[index], orderList[target] = orderList[target], orderList[index]
	return true
end

function Registry:MoveQuickFilter(id, delta)
	local db = self:EnsureDB()
	local moved = db and MoveInOrder(db.quickFilterOrder, id, delta) or false
	if moved then
		self:InvalidateCaches()
	end
	return moved
end

function Registry:MoveSorter(id, delta)
	local db = self:EnsureDB()
	local moved = db and MoveInOrder(db.sorterOrder, id, delta) or false
	if moved then
		self:InvalidateCaches()
	end
	return moved
end

-- Work from the already published roster only. Do not select or register
-- the draft, refresh the roster, or populate the per-friend filter cache.
local function GetDraftRoster()
	local list = BFL:GetModule("FriendsList")
	local privacy = BFL.StreamerMode
	if not list or not list.GetFriendsForBackground or list.bnetRosterIncomplete or list.chunkedFriendsListUpdate
		or (BFL.IsSocialActionRestricted and BFL.IsSocialActionRestricted())
		or (privacy and (privacy.maskRealID or privacy.maskBattleTag or (privacy.IsActive and privacy:IsActive())))
		or BetterFriendlistDB.streamerModeActive then return nil end
	local preview = BFL:GetModule("PreviewMode")
	if preview and preview.IsComponentEnabled and preview:IsComponentEnabled("friends") then return nil end
	local roster = list:GetFriendsForBackground()
	if not ReadableFilterTable(roster) or (#roster == 0 and not list.bnetDataReady) then return nil end

	return roster
end

function Registry:CanCountQuickFilterDraft()
	if not self:AreBuilderFeaturesEnabled() then return false end
	local ok, roster = pcall(GetDraftRoster)
	return ok and roster ~= nil
end

local function CountDraft(ast)
	local roster = GetDraftRoster()
	if not roster then return nil end
	local matches, stats = 0, {}
	for _, friend in ipairs(roster) do
		if not ReadableFilterTable(friend) then return nil end
		if BFL.HasSecretValues then
			for _, value in pairs(friend) do
				if BFL:IsSecret(value) then return nil end
			end
		end
		if friend.settingsSample or friend.bflSelf then return nil end
		stats.nodes = 0
		if EvaluateAST(ast, friend, 1, stats) then matches = matches + 1 end
		if stats.unavailable then return nil end
	end
	return matches, #roster
end

function Registry:CountQuickFilterDraft(ast)
	if not self:AreBuilderFeaturesEnabled() or not CanUseDraft(ast) then return nil end
	-- A live invite check or optional data provider may become unavailable.
	-- Never expose a partial count or propagate its error text into Settings.
	local ok, matches, total = pcall(CountDraft, ast)
	if ok then return matches, total end
	return nil
end

function Registry:CountQuickFilterMatches(id)
	local FriendsList = BFL:GetModule("FriendsList")
	local list = FriendsList and FriendsList:GetFriendsForBackground()
	if type(list) ~= "table" then
		return 0, 0
	end
	local matches = 0
	for _, friend in ipairs(list) do
		if self:EvaluateQuickFilter(id, friend) then
			matches = matches + 1
		end
	end
	return matches, #list
end
