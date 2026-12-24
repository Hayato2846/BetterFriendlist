-- Settings-only working copies. A draft never aliases SavedVariables or supplies a live filter.
local _, BFL = ...
local Settings = BFL:GetModule("Settings")
local Registry = BFL:GetModule("FilterSortRegistry")
local L = BFL.L or BFL_L
local Drafts = {}
Settings.QuickFilterDrafts = Drafts

local function Copy(value)
	if type(value) ~= "table" then return value end
	local result = {}
	for k, v in pairs(value) do result[k] = Copy(v) end
	return result
end

local function Trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function Condition(field, value, op)
	return { type = "condition", field = field, op = op or "is", value = value }
end

local function Rules(...)
	return { type = "group", op = "AND", children = { ... } }
end

local function Choices()
	return { labels = {}, values = {}, lookup = {} }
end

local function Add(t, value, label)
	if value == nil or t.lookup[value] or not label or label == "" then return end
	t.labels[#t.labels + 1], t.values[#t.values + 1], t.lookup[value] = label, value, label
end

local function AddClasses(t)
	for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
		local ordered = {}
		for token, name in pairs(names) do ordered[#ordered + 1] = { token, name } end
		table.sort(ordered, function(a, b) return a[2] < b[2] end)
		for _, pair in ipairs(ordered) do
			local color = BFL.ClassUtils and BFL.ClassUtils:GetClassColorByFile(pair[1])
			local label = color and color.colorStr and ("|c" .. color.colorStr .. pair[2] .. "|r") or pair[2]
			Add(t, pair[2], label)
		end
	end
end

local function Catalog(fields, entries)
	local ctx = { byID = {}, fields = Choices(), options = {}, templates = Choices(), recipes = {} }
	local labels = {
		online = L.FILTER_SEARCH_ONLINE, offline = L.FILTER_SEARCH_OFFLINE, afk = L.STATUS_AFK,
		dnd = L.STATUS_DND, mobile = L.STATUS_MOBILE, wow = "WoW", bnet = "Battle.net",
		Horde = FACTION_HORDE, Alliance = FACTION_ALLIANCE,
		blizzard = "Blizzard", custom = L.FRIEND_TAGS_SOURCE_CUSTOM,
	}
	local function AddField(field)
		local def = ctx.byID[field]
		if not def then return end
		Add(ctx.fields, field, field == "tag" and L.QF_TAG_TEXT or L[def.labelKey] or field)
		if def.type == "boolean" or def.values then
			local list = Choices()
			ctx.options[field] = list
			if def.type == "boolean" then
				Add(list, true, L.QF_YES)
				Add(list, false, L.QF_NO)
			else
				for _, v in ipairs(def.values) do Add(list, v, labels[v] or v) end
			end
		end
	end
	for _, def in ipairs(fields) do ctx.byID[def.id] = def end
	for _, id in ipairs({ "online", "invitable", "afk", "dnd", "favorite", "tagId", "group", "class", "lastOnline", "recentlyAdded" }) do
		AddField(id)
	end
	for _, def in ipairs(fields) do
		if not ctx.fields.lookup[def.id] then AddField(def.id) end
	end
	local options = ctx.options
	options.group, options.tagId, options.preset = Choices(), Choices(), Choices()
	local groups = BFL:GetModule("Groups")
	if groups then
		local ordered = groups:GetDisplayOrder(groups:GetAll())
		for _, group in ipairs(ordered) do
			if not group.builtin then Add(options.group, group.id, group.name) end
		end
	end
	local mythicTag
	local tags = BFL:GetModule("FriendTags")
	if tags and tags:CanDisplayTags("search") then
		for _, tag in ipairs(tags:GetAllTagDefinitions()) do
			if tags:ShouldIncludeTagOnSurface(tag, "search") then
				Add(options.tagId, tag.id, tag.name)
				local chip = tags.GetChipLabel and tags:GetChipLabel(tag)
				if not mythicTag and (Trim(tag.name):upper() == "M+" or Trim(chip):upper() == "M+") then
					mythicTag = tag.id
				end
			end
		end
	end
	local presets = { wow = true, wowonline = true, retail = true, forever = true, foreverruleset = true, ingame = true }
	for _, entry in ipairs(entries) do
		if presets[entry.id] then Add(options.preset, entry.id, entry.name) end
	end
	local function Recipe(key, label, ast)
		local id = "qf:" .. key
		Add(ctx.templates, id, label)
		ctx.recipes[id] = ast
	end
	Recipe("blank", L.FILTER_BUILDER_TEMPLATE_BLANK, Rules())
	Recipe("available", L.QF_AVAILABLE, Rules(Condition("online", true), Condition("afk", false), Condition("dnd", false)))
	if ctx.byID.invitable then
		for _, role in ipairs({ "healer", "tank" }) do
			local id = "blizzard:" .. role
			if options.tagId.lookup[id] then
				Recipe(role, role == "healer" and L.QF_HEALERS or L.QF_TANKS,
					Rules(Condition("invitable", true), Condition("tagId", id), Condition("afk", false)))
			end
		end
	end
	if mythicTag then
		Recipe("mythic", L.QF_MYTHIC, Rules(Condition("online", true), Condition("tagId", mythicTag), Condition("afk", false)))
	end
	if #options.group.values > 0 then
		Recipe("team", L.QF_GROUP_ONLINE, Rules(Condition("online", true), Condition("group", "")))
	end
	Recipe("away", L.QF_RANGE_TEMPLATE, Rules(Condition("online", false), Condition("lastOnline", { 30, 90 }, "between")))
	Recipe("inactive", L.QF_INACTIVE, Rules(Condition("online", false), Condition("lastOnline", 90, "gte"), Condition("favorite", false)))
	if BetterFriendlistDB and BetterFriendlistDB.enableRecentlyAddedGroup then
		Recipe("recent", L.QF_RECENT, Rules(Condition("recentlyAdded", 14, "lte")))
	end
	if #options.tagId.values > 0 then Recipe("untagged", L.QF_UNTAGGED, Rules(Condition("hasTag", false))) end
	for _, entry in ipairs(entries) do Add(ctx.templates, entry.id, entry.name) end
	return ctx
end

function Drafts:Options(ctx, field, op)
	if field == "class" and (op == "is" or op == "isnot" or op == "in" or op == "notin") then
		if not ctx.options.class then
			ctx.options.class = Choices()
			AddClasses(ctx.options.class)
		end
		if #ctx.options.class.values == 0 then return end
	elseif field == "class" then
		return
	end
	return ctx.options[field]
end

function Drafts:SetField(ctx, node, field)
	local def = ctx.byID[field]
	node.field = field
	node.op = def.type == "string" and field ~= "class" and "contains" or "is"
	node.value = ""
	if def.type == "boolean" then node.value = true end
end

function Drafts:SetOperator(ctx, node, op)
	local prev, v = node.op, node.value
	node.op = op
	if op == "empty" or op == "notempty" then
		node.value = nil
	elseif op == "between" then
		node.value = { type(v) == "table" and v[1] or v or "", "" }
	elseif op == "in" or op == "notin" then
		if type(v) ~= "table" then node.value = (v == nil or v == "") and {} or { v } end
	elseif type(v) == "table" then
		node.value = v[1] or ""
	elseif prev == "empty" or prev == "notempty" then
		node.value = ""
	end
end

local function RuleIssue(ctx, node)
	local def = ctx.byID[node.field]
	if not def then return L.QF_MISSING end
	local v, op = node.value, node.op
	if op == "empty" or op == "notempty" then return end
	if def.type == "boolean" then
		if type(v) ~= "boolean" then return L.QF_REQUIRED end
	elseif def.type == "number" then
		local function Valid(n)
			return type(n) == "number" and n >= 0 and n < math.huge
		end
		if op == "between" then
			if type(v) ~= "table" or not Valid(v[1]) or not Valid(v[2]) or v[1] > v[2] then return L.QF_RANGE end
		elseif not Valid(v) then return L.QF_NUMBER end
	else
		if v == nil or type(v) == "table" and #v == 0 then return L.QF_REQUIRED end
		local values = type(v) == "table" and v or { v }
		local choices = Drafts:Options(ctx, node.field, op)
		for _, value in ipairs(values) do
			-- Old copies of In Game deliberately exclude the empty client code.
			local legacyClient = node.field == "client" and op == "notin" and value == "" and #values > 1
			if not legacyClient and Trim(value) == "" then return L.QF_REQUIRED end
			if choices and not choices.lookup[value] and (node.field == "tagId" or node.field == "group" or node.field == "preset") then
				return L.QF_MISSING
			end
		end
	end
end

local function ValidateRules(ctx, group, state, depth)
	state.count = state.count + 1
	if depth > Registry.MAX_FILTER_DEPTH then state.error = L.QF_LIMIT; return end
	if #group.children == 0 and not (depth == 1 and state.matchAll) then state.error = L.QF_EMPTY end
	local flags = {}
	for _, node in ipairs(group.children) do
		if node.type == "group" then
			ValidateRules(ctx, node, state, depth + 1)
		else
			state.count = state.count + 1
			local problem = depth >= Registry.MAX_FILTER_DEPTH and L.QF_LIMIT or RuleIssue(ctx, node)
			if problem then state.issues[node] = problem; state.error = state.error or problem end
			if group.op == "AND" and type(node.value) == "boolean" then
				local enabled = node.value
				if node.op == "isnot" then enabled = not enabled end
				if node.negate then enabled = not enabled end
				if flags[node.field] ~= nil and flags[node.field] ~= enabled then state.warning = L.QF_CONFLICT end
				flags[node.field] = enabled
			end
		end
	end
	if flags.online == false and (flags.invitable or flags.afk or flags.dnd) then state.warning = L.QF_CONFLICT end
end

function Drafts:Validate(draft, ctx)
	-- The All Friends template can be empty, but a Smart Group needs an explicit rule.
	local state = { issues = {}, count = 0, matchAll = draft.matchAll and not draft.smartGroup }
	ValidateRules(ctx, draft.ast, state, 1)
	if state.count > Registry.MAX_FILTER_NODES then state.error = L.QF_LIMIT end
	draft.invalid = state.error
	local name = Trim(draft.name)
	if name == "" then state.nameError = L.QF_NAME end
	for id, label in pairs(ctx.templates.lookup) do
		if id ~= draft.id and id:sub(1, 3) ~= "qf:" and name:lower() == label:lower() then state.nameError = L.QF_DUPLICATE end
	end
	return state
end

function Drafts:IsSmartGroup(id)
	local filters = BetterFriendlistDB and BetterFriendlistDB.customQuickFilters
	local saved = filters and filters[id]
	return type(saved) == "table" and saved.smartGroup == true
end

function Drafts:Template(ctx, template, existing)
	if template == "__blank" then template = "qf:blank" end
	local recipe = ctx.recipes[template]
	local source = not recipe and Registry:ResolveQuickFilter(template, false)
	if not recipe and (not source or source.id ~= template or not ctx.templates.lookup[template]) then return end
	local label = ctx.templates.lookup[template]
	local ast = recipe or Registry:GetSettingsTemplateRules("filter", template)
	-- Imported filters may contain a single condition as their root or named range bounds.
	if ast.type == "condition" then ast = Rules(ast) end
	local function Editable(node)
		if node.type == "group" then
			for _, child in ipairs(node.children) do Editable(child) end
		elseif node.op == "between" and type(node.value) == "table" then
			local v = node.value
			node.value = { tonumber(v[1] or v.min) or v[1] or v.min or "", tonumber(v[2] or v.max) or v[2] or v.max or "" }
		end
	end
	ast = Copy(ast)
	Editable(ast)
	local icon = source and source.icon or "Interface\\AddOns\\BetterFriendlist\\Icons\\filter-all"
	local name = existing and source.name or recipe and (template == "qf:blank" and "" or label) or label .. " " .. L.FILTER_BUILDER_COPY_SUFFIX
	return {
		id = existing and template or nil, template = template, name = name, icon = icon,
		-- A copy of All Friends or an existing empty root intentionally matches everyone.
		matchAll = source and #ast.children == 0 or nil,
		smartGroup = existing == true and self:IsSmartGroup(template),
		visible = not existing or Registry:IsQuickFilterVisible(template), ast = ast, dirty = not existing,
	}
end

function Drafts:Session(tab)
	local db = BetterFriendlistDB
	local s = tab.bflQuickSession
	if not s or s.source ~= db.customQuickFilters then
		s = { source = db.customQuickFilters, drafts = {}, serial = 0 }
		tab.bflQuickSession = s
	end
	return s
end

function Drafts:Start(tab, template, existing)
	local s = self:Session(tab)
	s.confirmDelete = nil
	if existing then
		s.active = template
	else
		s.serial = s.serial + 1
		s.active = "new:" .. s.serial
	end
	s.template = template or "qf:blank"
end

function Drafts:Close(tab)
	local s = self:Session(tab)
	s.active, s.template, s.confirmDelete, s.catalog = nil, nil, nil, nil
end

function Drafts:Build(tab, fields, entries)
	local s = self:Session(tab)
	if not s.active then return end
	local ctx = Catalog(fields, entries)
	local draft = s.drafts[s.active]
	if not draft then
		draft = self:Template(ctx, s.template, s.active == s.template)
		if not draft then self:Close(tab); return end
		s.drafts[s.active] = draft
	end
	s.catalog = ctx
	return draft, ctx
end

function Settings:GetQuickFilterDraft()
	local tab = self:GetFilterSortTabHost()
	local s = tab and tab.bflQuickSession
	if s and tab.bflBuilderKind == "filter" and BetterFriendlistDB and BetterFriendlistDB.enableBetaFeatures
		and s.source == BetterFriendlistDB.customQuickFilters then
		return s.drafts[s.active]
	end
end

function Settings:GetQuickFilterRuleLabel(node)
	local tab = self:GetFilterSortTabHost()
	local s = tab and tab.bflQuickSession
	local ctx = s and s.catalog
	if not ctx then return L.QF_RULES end
	local field = ctx.fields.lookup[node.field] or L.QF_MISSING
	local op = L["FILTER_BUILDER_OP_" .. node.op:upper()] or node.op
	local parts = { field, op }
	local opts = Drafts:Options(ctx, node.field, node.op)
	if node.value ~= nil then
		local vals = type(node.value) == "table" and node.value or { node.value }
		local text = {}
		for _, v in ipairs(vals) do
			text[#text + 1] = opts and (opts.lookup[v] or L.QF_MISSING) or tostring(v)
		end
		parts[#parts + 1] = table.concat(text, node.op == "between" and " – " or ", ")
	end
	if node.field == "lastOnline" or node.field == "recentlyAdded" then parts[#parts + 1] = L.SETTINGS_DURATION_DAYS end
	return (node.negate and L.QF_NOT .. " " or "") .. table.concat(parts, " ")
end
