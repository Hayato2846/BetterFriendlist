-- Reuse the Settings controls and their per-parent pools. Only explicit Apply commits rules.
local _, BFL = ...
local Settings = BFL:GetModule("Settings")
local L, I = BFL.L or BFL_L, Settings.internals
local Drafts = Settings.QuickFilterDrafts
local Registry = BFL:GetModule("FilterSortRegistry")
local Build, Bind, Region = I.BuildFrame, I.BindBuildScript, I.BuildRegion

local function Text(row, key, value, font)
	local t = Region("qf." .. key, row, "FontString", nil, "OVERLAY", font or "BetterFriendlistFontHighlightSmall")
	t:SetJustifyH("LEFT")
	t:SetText(value)
	return t
end

local function Input(row, role, value, width, changed, commit)
	local box = Build("qf." .. role, "EditBox", nil, row, "InputBoxTemplate")
	box:SetSize(width, 22)
	box:SetAutoFocus(false)
	box:SetFontObject("BetterFriendlistFontHighlight")
	box:SetText(tostring(value or ""))
	box:SetCursorPosition(0)
	Bind(box, "OnTextChanged", function(self, user)
		if user then changed(self:GetText()) end
	end)
	Bind(box, "OnEnterPressed", function(self) self:ClearFocus() end)
	Bind(box, "OnEscapePressed", function(self) self:ClearFocus() end)
	Bind(box, "OnEditFocusLost", function() commit() end)
	return box
end

local function Checkbox(row, label, checked, action)
	local box = Build("qf.checkbox", "CheckButton", nil, row,
		BFL.IsClassic and "InterfaceOptionsCheckButtonTemplate" or "SettingsCheckboxTemplate")
	box:SetSize(22, 22)
	box:SetChecked(checked)
	local t = Text(row, "checkbox", label)
	t:SetPoint("LEFT", box, "RIGHT", 3, 0)
	t:SetWordWrap(false)
	Bind(box, "OnClick", function(self) action(self:GetChecked() == true) end)
	return box, t
end

local function LabelledChoices(choices, selected)
	if choices.lookup[selected] then return choices end
	local labels, values = {}, {}
	for i, v in ipairs(choices.values) do labels[i], values[i] = choices.labels[i], v end
	local blank = selected == nil or selected == ""
	table.insert(labels, 1, blank and L.QF_CHOOSE or L.QF_MISSING)
	table.insert(values, 1, blank and "" or selected)
	return { labels = labels, values = values }
end

local function CountLabel(draft, state)
	if state.error then return state.error end
	local matched, total = Registry:CountQuickFilterDraft(draft.ast)
	return matched and string.format(L.QF_REAL_COUNT, matched, total) or L.QF_NO_DATA
end

local function Summary(settings, node)
	if node.type == "condition" then return settings:GetQuickFilterRuleLabel(node) end
	local parts = {}
	for i, child in ipairs(node.children) do parts[i] = Summary(settings, child) end
	return (node.negate and L.QF_NOT .. " " or "") .. (node.op == "OR" and L.QF_ANY or L.QF_ALL)
		.. " (" .. table.concat(parts, " · ") .. ")"
end

function Settings:BuildQuickFilterForm(ui, draft, ctx)
	local s, tab, review = ui.session, ui.tab, ui.review
	local key = s.active
	local state = Drafts:Validate(draft, ctx)
	local labels = {}
	local advanced = s.advanced == true
	local function current()
		return tab.bflQuickSession == s and s.active == key and s.drafts[key] == draft
			and tab.bflBuilderKind == "filter" and BetterFriendlistDB and BetterFriendlistDB.enableBetaFeatures
			and s.source == BetterFriendlistDB.customQuickFilters
	end
	local function Row(role, height, depth)
		local row = ui.row(ui.content, "qf-" .. role, height, 2 + (depth or 0) * 9, 2)
		ui.frames[#ui.frames + 1] = row
		return row
	end
	local function Help(row, control, label, id, help)
		ui.guide(row, control, label, "qf/" .. key .. "/" .. id, help)
	end
	local function Refresh(changed)
		if not current() then return end
		if changed then draft.dirty = true end
		if review then review:InvalidateEditorRuleComparison() end
		ui.refresh()
	end
	local function Return(savedID)
		Drafts:Close(tab)
		if review then review:ResetScroll() end
		ui.refresh(savedID)
	end
	local rosterVersion, settingsVersion, tagsVersion, available, typing
	local function UpdateCount()
		rosterVersion, settingsVersion, tagsVersion = BFL.FriendsListVersion, BFL.SettingsVersion, BFL.FriendTagsVersion
		available = Registry:CanCountQuickFilterDraft()
		labels.count:SetText(state.error and "" or available and CountLabel(draft, state) or L.QF_NO_DATA)
	end
	local function UpdateStatus(editing)
		if not current() or not labels.apply then return end
		state = Drafts:Validate(draft, ctx)
		local issue = state.nameError or state.error or state.warning
		labels.apply:SetEnabled(draft.dirty and not (state.error or state.nameError))
		labels.status:SetText(issue and ("|cffffaa66" .. issue .. "|r") or "")
		typing = editing
		if editing then labels.count:SetText("") else UpdateCount() end
		local summary = ""
		if not state.error then
			summary = draft.matchAll and #draft.ast.children == 0 and ctx.templates.lookup.all or Summary(self, draft.ast)
		end
		labels.summary:SetText(summary)
		for node, t in pairs(labels.issues) do t:SetText(state.issues[node] and "|cffffaa66!|r" or "") end
		if review then review:QueueSample() end
	end
	local function Changed()
		draft.dirty = true
		UpdateStatus(true)
	end
	local function CommitInput() UpdateStatus(false) end

	local nav = Row("navigation", 28)
	local back = ui.button(nav, L.QF_BACK, 146, Return)
	back:SetPoint("LEFT")
	Help(nav, back, L.QF_BACK, "back", "QF_BACK_HELP")
	local list = { labels = {}, values = {} }
	for _, entry in ipairs(ui.entries) do
		if entry.isCustom then
			local pending = s.drafts[entry.id]
			local value = pending and pending.name or entry.name
			table.insert(list.labels, (pending and pending.dirty and "* " or "") .. value)
			table.insert(list.values, entry.id)
		end
	end
	for index = 1, s.serial do
		local id = "new:" .. index
		local pending = s.drafts[id]
		if pending then
			table.insert(list.labels, "* " .. (pending.name ~= "" and pending.name or L.FILTER_BUILDER_NEW_FILTER))
			table.insert(list.values, id)
		end
	end
	local select = ui.dropdown(nav, list, key, function(id)
		if id == key then return end
		Drafts:Start(tab, id, true)
		if s.drafts[id] and not s.drafts[id].id then s.template = s.drafts[id].template end
		if not s.drafts[id] or s.drafts[id].id then tab.bflSelectedFilterId = id end
		ui.refresh()
	end, 154)
	select:SetPoint("RIGHT")
	Help(nav, select, L.FILTER_BUILDER_FILTERS, "choose", "QF_NEW_HELP")
	if not draft.id then
		local templateRow = Row("template", 30)
		local title = Text(templateRow, "template", L.FILTER_BUILDER_TEMPLATE)
		title:SetPoint("LEFT", 5, 0)
		local template = ui.dropdown(templateRow, ctx.templates, draft.template, function(id)
			if id == draft.template then return end
			local replacement = Drafts:Template(ctx, id, false)
			if not replacement then return end
			if draft.customName then replacement.name, replacement.customName = draft.name, true end
			s.template = id
			if draft.customIcon then replacement.icon, replacement.customIcon = draft.icon, true end
			replacement.visible, replacement.smartGroup = draft.visible, draft.smartGroup
			s.drafts[key] = replacement
			ui.refresh()
		end, 204)
		template:SetPoint("RIGHT")
		Help(templateRow, template, L.FILTER_BUILDER_TEMPLATE, "template", "QF_NEW_HELP")
	end
	local nameRow = Row("name", 34)
	local icon = ui.button(nameRow, BFL.FormatIcon(draft.icon, 18) .. " " .. L.FILTER_BUILDER_ICON, 90, function(button)
		if not BFL.ShowIconSelector then return end
		BFL.ShowIconSelector(button, draft.icon, function(value)
			if not current() then return end
			draft.icon, draft.customIcon = value, true
			Refresh(true)
		end)
	end)
	icon:SetPoint("RIGHT", -2, 0)
	local name = Text(nameRow, "title", L.FILTER_BUILDER_NAME)
	name:SetPoint("LEFT", 5, 0)
	local box = Input(nameRow, "name", draft.name, 160, function(value)
		draft.name, draft.customName = value, true
		Changed()
	end, CommitInput)
	box:SetPoint("LEFT", name, "RIGHT", 12, 0)
	box:SetPoint("RIGHT", icon, "LEFT", -9, 0)
	Help(nameRow, box, L.FILTER_BUILDER_NAME, "name", "SETTINGS_COMPARE_FILTER_NAME")
	Help(nameRow, icon, L.FILTER_BUILDER_ICON, "icon", "SETTINGS_COMPARE_FILTER_ICON")

	local function ValueControl(row, node, def, path, compactField)
		local op, field, value = node.op, node.field, node.value
		if op == "empty" or op == "notempty" then return end
		local many = op == "in" or op == "notin"
		local choices = Drafts:Options(ctx, field, op)
		local width = BFL.IsClassic and 133 or 158
		local function HelpValue(control, key)
			Help(row, control, ctx.fields.lookup[field], path .. "/value" .. key, "SETTINGS_COMPARE_RULE_VALUE")
		end
		if choices and many then
			local values = type(value) == "table" and value or { value }
			local labels = { labels = {}, values = {} }
			for k, id in ipairs(choices.values) do
				local included
				for _, v in ipairs(values) do if v == id then included = true end end
				table.insert(labels.labels, (included and "|cff80df80+ |r" or "") .. choices.labels[k])
				table.insert(labels.values, id)
			end
			for _, id in ipairs(values) do
				if not choices.lookup[id] then
					table.insert(labels.labels, "|cffff9966+ " .. L.QF_MISSING .. "|r")
					table.insert(labels.values, id)
				end
			end
			table.insert(labels.labels, 1, #values > 0 and (tostring(#values) .. " · " .. (choices.lookup[values[1]] or L.QF_MISSING)) or L.QF_CHOOSE)
			table.insert(labels.values, 1, "")
			local dd = ui.dropdown(row, labels, "", function(id)
				if id == "" then return end
				node.value = values
				for i, old in ipairs(values) do
					if id == old then table.remove(values, i); Refresh(true); return end
				end
				values[#values + 1] = id
				Refresh(true)
			end, compactField and (BFL.IsClassic and 85 or 112) or width)
			if compactField then dd:SetPoint("LEFT", compactField, "RIGHT", 4, 0)
			else dd:SetPoint("TOPLEFT", 4, -33) end
			HelpValue(dd, "")
		elseif choices then
			local dd = ui.dropdown(row, LabelledChoices(choices, value), value, function(v)
				if v == "" then return end
				node.value = v
				Refresh(true)
			end, compactField and (BFL.IsClassic and 85 or 112) or width)
			if compactField then dd:SetPoint("LEFT", compactField, "RIGHT", 4, 0)
			else dd:SetPoint("TOPLEFT", 4, -33) end
			HelpValue(dd, "")
		else
			local numeric, range = def.type == "number", op == "between"
			local function Entry(index, offset, w)
				local v = value
				if range and type(value) == "table" then
					v = value[index] or value[index == 1 and "min" or "max"]
				elseif type(value) == "table" then v = table.concat(value, ", ") end
				local input = Input(row, "value", v, w, function(text)
					local parsed = text
					if numeric then
						parsed = tonumber(text) or text
					elseif many then
						parsed = {}
						for token in text:gmatch("[^,]+") do
							token = token:match("^%s*(.-)%s*$")
							if token ~= "" then parsed[#parsed + 1] = token end
						end
					end
					if range then
						local old = type(node.value) == "table" and node.value or {}
						node.value = { old[1] or old.min or "", old[2] or old.max or "" }
						node.value[index] = parsed
					else node.value = parsed end
					Changed()
				end, CommitInput)
				input:SetPoint("TOPLEFT", offset, -35)
				if numeric then I.CenterNumericInput(input) else input:SetJustifyH("LEFT") end
				HelpValue(input, tostring(index))
			end
			Entry(1, 10, range and 54 or numeric and 75 or 142)
			if range then
				Text(row, "dash", "–"):SetPoint("TOPLEFT", 68, -38)
				Entry(2, 83, 54)
			end
			if field == "lastOnline" or field == "recentlyAdded" then
				Text(row, "days", L.SETTINGS_DURATION_DAYS):SetPoint("TOPLEFT", range and 145 or 93, -38)
			end
		end
	end

	local function NodeRows(group, depth, path, owner, position)
		local header = Row("join", 30, depth)
		local join = ui.dropdown(header, { labels = { L.QF_ALL, L.QF_ANY }, values = { "AND", "OR" } }, group.op, function(v)
			group.op = v
			Refresh(true)
		end, BFL.IsClassic and 136 or 154)
		join:SetPoint("LEFT", 2, 0)
		Help(header, join, L.QF_RULES, path .. "/join", "SETTINGS_COMPARE_RULE_GROUP")
		if advanced or group.negate then
			local exclude, label = Checkbox(header, L.QF_NOT, group.negate, function(v)
				group.negate = v
				Refresh(true)
			end)
			exclude:SetPoint("LEFT", join, "RIGHT", 4, 0)
			label:SetPoint("RIGHT", header, "RIGHT", owner and -32 or -2, 0)
			Help(header, exclude, L.QF_NOT, path .. "/exclude", "SETTINGS_COMPARE_RULE_NEGATE")
		end
		if owner then
			local remove = ui.button(header, "X", 26, function()
				table.remove(owner.children, position)
				Refresh(true)
			end)
			remove:SetPoint("RIGHT")
			Help(header, remove, L.FILTER_BUILDER_DELETE, path .. "/remove", "SETTINGS_COMPARE_RULE_DELETE_GROUP")
		end
		for i, node in ipairs(group.children) do
			local id = path .. "/" .. i
			if node.type == "group" then
				NodeRows(node, depth + 1, id, group, i)
			else
				local def = ctx.byID[node.field] or { id = node.field }
				local compact = not advanced and not node.negate and def.type == "boolean" and node.op == "is"
				local row = Row("condition", compact and 30 or 63, depth)
				local field = ui.dropdown(row, ctx.fields, node.field, function(v)
					if node.field == v then return end
					Drafts:SetField(ctx, node, v)
					Refresh(true)
				end, BFL.IsClassic and 110 or 135)
				field:SetPoint("TOPLEFT", 4, -3)
				Help(row, field, ctx.fields.lookup[node.field] or L.QF_MISSING, id .. "/field", "SETTINGS_COMPARE_RULE_FIELD")
				if not compact then
					local operators = Registry:GetOperatorsForField(node.field)
					-- Show legacy operators as stored, never as the first available alternative.
					local present = false
					for _, op in ipairs(operators) do if op == node.op then present = true end end
					if not present then operators[#operators + 1] = node.op end
					local operator = ui.dropdown(row, ui.operators(operators), node.op, function(v)
						if node.op == v then return end
						Drafts:SetOperator(ctx, node, v)
						Refresh(true)
					end, BFL.IsClassic and 101 or 121)
					operator:SetPoint("LEFT", field, "RIGHT", 4, 0)
					Help(row, operator, L.FILTER_BUILDER_OP_IS, id .. "/operator", "SETTINGS_COMPARE_RULE_OPERATOR")
				end
				local remove = ui.button(row, "X", 26, function()
					table.remove(group.children, i)
					Refresh(true)
				end)
				remove:SetPoint("TOPRIGHT", 0, -4)
				Help(row, remove, L.FILTER_BUILDER_DELETE, id .. "/remove", "SETTINGS_COMPARE_RULE_DELETE_CONDITION")
				ValueControl(row, node, def, id, compact and field)
				if advanced or node.negate then
					local down = ui.button(row, L.FILTER_BUILDER_DOWN or "Down", 52, function()
						if i < #group.children then
							group.children[i], group.children[i + 1] = group.children[i + 1], node
							Refresh(true)
						end
					end)
					down:SetPoint("BOTTOMRIGHT", 0, 5)
					down:SetEnabled(i < #group.children)
					Help(row, down, L.FILTER_BUILDER_DOWN, id .. "/down", "SETTINGS_COMPARE_RULE_MOVE")
					local up = ui.button(row, L.FILTER_BUILDER_UP or "Up", 44, function()
						if i > 1 then
							group.children[i], group.children[i - 1] = group.children[i - 1], node
							Refresh(true)
						end
					end)
					up:SetPoint("RIGHT", down, "LEFT", -2, 0)
					up:SetEnabled(i > 1)
					Help(row, up, L.FILTER_BUILDER_UP, id .. "/up", "SETTINGS_COMPARE_RULE_MOVE")
					local invert = ui.button(row, (node.negate and "|cff7ce5d8" or "|cffbababa") .. L.QF_NOT .. "|r", 80, function()
						node.negate = not node.negate
						Refresh(true)
					end)
					invert:SetPoint("TOPRIGHT", remove, "TOPLEFT", -3, 0)
					Help(row, invert, L.QF_NOT, id .. "/negate", "SETTINGS_COMPARE_RULE_NEGATE")
				end
				local issue = Text(row, "warning", "")
				issue:SetPoint("LEFT", row, "LEFT", -6, 0)
				labels.issues[node] = issue
			end
		end
		local footer = Row("add", 31, depth)
		local canAdd = depth + 2 <= Registry.MAX_FILTER_DEPTH and state.count < Registry.MAX_FILTER_NODES
		local fields = { labels = { "+ " .. L.FILTER_BUILDER_ADD_CONDITION }, values = { "" } }
		for i, field in ipairs(ctx.fields.values) do
			fields.labels[i + 1], fields.values[i + 1] = ctx.fields.labels[i], field
		end
		local add = ui.dropdown(footer, fields, "", function(field)
			if not canAdd or field == "" then return end
			local new = { type = "condition" }
			Drafts:SetField(ctx, new, field)
			table.insert(group.children, new)
			Refresh(true)
		end, BFL.IsClassic and 132 or 159)
		add:SetPoint("LEFT", 2, 0)
		if add.SetEnabled then add:SetEnabled(canAdd) end
		Help(footer, add, L.FILTER_BUILDER_ADD_CONDITION, path .. "/add", "QF_NEW_HELP")
		if not advanced then return end
		local block = ui.button(footer, "+ " .. L.QF_BLOCK, 142, function()
			table.insert(group.children, { type = "group", op = "AND", children = {} })
			Refresh(true)
		end)
		block:SetPoint("RIGHT")
		block:SetEnabled(canAdd and depth + 3 <= Registry.MAX_FILTER_DEPTH and state.count + 2 <= Registry.MAX_FILTER_NODES)
		Help(footer, block, L.QF_ADD_BLOCK, path .. "/group", "SETTINGS_COMPARE_RULE_ADD_GROUP")
	end

	labels.issues = {}
	local toolbar = Row("options", 26)
	local mode, modeText = Checkbox(toolbar, L.SETTINGS_TAB_ADVANCED, advanced, function(v)
		s.advanced = v
		Refresh()
	end)
	mode:SetPoint("RIGHT", -112, 0)
	modeText:SetPoint("RIGHT", toolbar, "RIGHT", -2, 0)
	Help(toolbar, mode, L.SETTINGS_TAB_ADVANCED, "advanced", "QF_ADVANCED_HELP")
	local rules = Text(toolbar, "rules", L.QF_RULES, "BetterFriendlistFontNormalSmall")
	rules:SetPoint("LEFT", 5, 0)
	NodeRows(draft.ast, 0, "root")
	local visibility = Row("visibility", 27)
	local checked = Checkbox(visibility, L.QF_MENU, draft.visible, function(v)
		draft.visible = v
		Refresh(true)
	end)
	checked:SetPoint("LEFT", 3, 0)
	Help(visibility, checked, L.QF_MENU, "visible", "SETTINGS_COMPARE_RULE_VISIBILITY")
	local smart = Row("smart-group", 27)
	smart.BFL_SettingHelpKey = "QF_SMART_SHOW"
	local smartCheck, smartLabel = Checkbox(smart, L.QF_SMART_SHOW, draft.smartGroup, function(v)
		draft.smartGroup = v
		Refresh(true)
	end)
	smartCheck:SetPoint("LEFT", 3, 0)
	smartLabel:SetPoint("RIGHT", smart, "RIGHT", -50, 0)
	Help(smart, smartCheck, L.QF_SMART_SHOW, "smartGroup", "QF_SMART_HELP")
	local summary = Row("summary", 36)
	labels.summary = Text(summary, "summary", "")
	labels.summary:SetPoint("TOPLEFT", 5, -2)
	labels.summary:SetPoint("RIGHT", summary, "RIGHT", -4, 0)
	labels.summary:SetWordWrap(true)
	labels.summary:SetMaxLines(2)
	local stats = Row("stats", 37)
	labels.count = Text(stats, "count", "", "BetterFriendlistFontNormalSmall")
	labels.count:SetPoint("TOPLEFT", 5, -1)
	-- The pooled stats row receives updates only while the editor is visible.
	-- Re-evaluate the roster only on a published change, never on a keystroke.
	local elapsed = 0
	Bind(stats, "OnUpdate", function(_, dt)
		elapsed = elapsed + dt
		if elapsed < 0.3 then return end
		elapsed = 0
		if not current() then labels.count:SetText(""); return end
		if typing or state.error then return end
		if rosterVersion ~= BFL.FriendsListVersion or settingsVersion ~= BFL.SettingsVersion
			or tagsVersion ~= BFL.FriendTagsVersion or available ~= Registry:CanCountQuickFilterDraft() then
			UpdateCount()
			if review then review:QueueSample() end
		end
	end)
	labels.status = Text(stats, "status", "")
	labels.status:SetPoint("BOTTOMLEFT", 5, 1)
	labels.status:SetPoint("BOTTOMRIGHT", -4, 1)
	labels.status:SetWordWrap(true)
	local actions = Row("actions", 30)
	labels.apply = ui.button(actions, draft.id and L.QF_APPLY or L.FILTER_BUILDER_CREATE, 127, function()
		if not current() or not draft.dirty then return end
		local check = Drafts:Validate(draft, ctx)
		if check.error or check.nameError then UpdateStatus(); return end
		local id = Registry:SaveQuickFilterDraft(draft.id, draft)
		if not id then labels.status:SetText(L.QF_MISSING); return end
		tab.bflSelectedFilterId = id
		s.drafts[key] = nil
		Return(id)
	end)
	labels.apply:SetPoint("RIGHT", -1, 0)
	local discard = ui.button(actions, L.QF_DISCARD, 127, function()
		s.drafts[key] = nil
		Return()
	end)
	discard:SetPoint("RIGHT", labels.apply, "LEFT", -6, 0)
	Help(actions, labels.apply, labels.apply:GetText(), "apply", "QF_NEW_HELP")
	Help(actions, discard, L.QF_DISCARD, "discard", "SETTINGS_COMPARE_EDITOR_CANCEL")
	UpdateStatus()
end
