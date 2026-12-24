local _, BFL = ...
local Registry = BFL:GetModule("FilterSortRegistry")
local AddUnique, BFL_ICON_PREFIX, BUILTIN_QUICK_FILTER_MAP, ChainContainsField, DeepCopy, EvaluateAST,
	FILTER_FIELDS, FILTER_FIELD_MAP, GetLocale, NormalizeGroup, NormalizeIconRef, NormalizeLocationSortID,
	NormalizeSorterChain, OPERATORS_BY_TYPE, SORT_FIELDS, SafeString = BFL.FilterSortEditorSources()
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
	elseif id == "wow" then
		return {
			type = "group",
			op = "OR",
			children = {
				{ type = "condition", field = "type", op = "is", value = "wow" },
				{ type = "condition", field = "client", op = "is", value = BNET_CLIENT_WOW or "WoW" },
			},
		}
	elseif id == "wowonline" then
		return {
			type = "group",
			op = "AND",
			children = {
				{ type = "condition", field = "online", op = "is", value = true },
				GetBuiltinFilterAST("wow"),
			},
		}
	elseif id == "hideafk" then
		return {
			type = "group",
			op = "AND",
			children = {
				{ type = "condition", field = "afk", op = "is", value = false },
				{ type = "condition", field = "dnd", op = "is", value = false },
			},
		}
	elseif id == "retail" then
		return {
			type = "group",
			op = "AND",
			children = {
				GetBuiltinFilterAST("wow"),
				{ type = "condition", field = "wowProject", op = "is", value = WOW_PROJECT_MAINLINE or WOW_PROJECT_ID or 1 },
			},
		}
	elseif id == "forever" then
		return {
			type = "group",
			op = "AND",
			children = {
				GetBuiltinFilterAST("wowonline"),
				{ type = "condition", field = "wowProject", op = "is", value = WOW_PROJECT_CAMELOT or 18 },
			},
		}
	elseif id == "ingame" then
		return {
			type = "group",
			op = "AND",
			children = {
				{ type = "condition", field = "online", op = "is", value = true },
				{ type = "condition", field = "client", op = "notin", value = { "", "App", "BSAp" } },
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

function Registry:UpdateCustomQuickFilter(id, patch)
	local db = self:EnsureDB()
	if not db or not db.customQuickFilters[id] or type(patch) ~= "table" then
		return false
	end
	local filter = db.customQuickFilters[id]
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
	if patch.ast ~= nil and db.quickFilter == id then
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
	db.customQuickFilters[id] = nil
	db.quickFilterVisibility[id] = nil
	self:RemoveFromOrder(db.quickFilterOrder, id)
	self:InvalidateCaches()
	self:NormalizeCurrentSelections()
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
