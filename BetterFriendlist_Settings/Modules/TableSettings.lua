local _, BFL = ...

local TableSettings = BFL:RegisterModule("TableSettings", {})

-- Share declarative control definitions with BFL's active settings components.
local function RegisterControls(app, controls)
	local model = BFL:GetModule("TableView")
	if not model then return end
	local L = BFL.L
	local page = "friends.table"
	local function Refresh() controls.refresh() end
	local function Focus(id) model.editorFocus = id; Refresh() end
	local function IsCustom() return model:EditorColumn().format ~= nil end
	local function IsTagsColumn() return model:EditorColumn().id == "tags" end
	local function CanStyle() return model:CanStyleColumn(model:EditorColumn()) end
	local function GetWrapMode() return model:Draft().wrap and "wrap" or "truncate" end
	local function SetWrapMode(value) model:Draft().wrap = value == "wrap"; Refresh() end
	controls.page({ id = page, category = "friends", title = L.TABLE_STYLE, description = L.TABLE_STYLE_DESC,
		iconKey = "bfl-friends-display", order = 95,
		visibleWhen = function() local ui = BFL:GetModule("FriendsUI"); return ui and ui:IsTableActive() end })
	controls.group(page, "columns", L.TABLE_COLUMNS, 100)
	controls.dropdown(page, { id = "table.view", group = "columns", label = L.TABLE_VIEW, order = 100,
		listFunc = function()
			local options, order = { friends = L.FRIENDS_UI_SECTION_FRIENDS }, { "friends" }
			if model:HasView("recent_allies") then
				options.recent_allies, order[2] = L.FRIENDS_UI_SECTION_RECENT_ALLIES, "recent_allies"
			end
			return options, order
		end,
		getValue = function() return model.editorView end,
		setValue = function(value)
			if model.editorView ~= value then model.lastToken = nil end
			model.editorView = value
			model.editorID = nil
			Refresh()
		end })
	controls.button(page, { id = "table.savedViews", group = "columns", guideKey = "TABLE_SAVED_VIEWS",
		label = L.TABLE_SAVED_VIEWS, desc = L.TABLE_SAVED_VIEWS_HELP, order = 101,
		onClick = function(button)
			BFL.CreateContextMenu(button, function(_, root) model:PopulateSavedViewsMenu(root, model.editorView) end)
		end })
	local packs = BFL:GetModule("ClassIconPacks")
	controls.dropdown(page, { id = "table.classIcons", group = "columns", guideKey = "TABLE_CLASS_ICON_STYLE",
		label = L.TABLE_CLASS_ICON_STYLE, desc = L.TABLE_CLASS_ICON_STYLE_DESC, order = 103,
		visibleWhen = function() return packs and packs:HasChoices() end,
		listFunc = function() return packs:GetChoices() end,
		getValue = function() return packs:GetSelection() end,
		setValue = function(style)
			packs:SetSelection(style)
			Refresh()
		end })
	controls.button(page, { id = "table.add", group = "columns", label = L.TABLE_NEW_COLUMN, buttonText = ADD, order = 105,
		onClick = function() model:CreateColumn(); Focus("table.title") end })
	controls.reorder(page, { id = "table.columns", group = "columns", guideKey = "TABLE_COLUMNS", label = L.TABLE_COLUMNS, desc = L.TABLE_HEADER_HELP, order = 110,
		getEntries = function()
			local entries = {}
			for _, column in ipairs(model:GetReadLayout(model.editorView).columns) do
				entries[#entries + 1] = { id = column.id, name = model:Title(column), visible = column.visible }
			end
			return entries
		end,
		moveEntry = function(from, target, after) model:MoveColumn(model.editorView, from, target, after) end,
		entryToggle = {
			getValue = function(id) local column = model:FindReadColumn(model.editorView, id); return column and column.visible end,
			setValue = function(id, _, value) model:SetVisible(model.editorView, id, value) end,
		},
		showAddButton = false, showRemoveButton = false, trackCustomized = false,
		rowActions = {
			{ label = EDIT, onClick = function(id) model.editorID = id; Focus("table.selected") end },
			{ label = DELETE, visibleWhen = function(_, id) return id:match("^custom:") ~= nil end,
				onClick = function(id) model:ConfirmReset(model.editorView, id) end },
		},
	})

	controls.button(page, { id = "table.reset.widths", group = "columns", label = L.TABLE_RESET_WIDTHS, buttonText = RESET, order = 130,
		onClick = function() model:ResetColumnWidths(model.editorView) end })
	controls.button(page, { id = "table.reset.layout", group = "columns", label = L.TABLE_RESET_LAYOUT, buttonText = RESET, order = 140,
		onClick = function() model:ConfirmReset(model.editorView) end })
	controls.group(page, "editor", L.TABLE_EDIT_COLUMN, 200)
	controls.dropdown(page, { id = "table.selected", group = "editor", label = L.TABLE_EDIT_COLUMN, order = 200,
		listFunc = function()
			local options, order = {}, {}
			for _, column in ipairs(model:GetReadLayout(model.editorView).columns) do options[column.id] = model:Title(column); order[#order + 1] = column.id end
			return options, order
		end,
		getValue = function() return model:EditorColumn().id end,
		setValue = function(id) model.editorID = id; Refresh() end })
	controls.checkbox(page, { id = "table.showHeader", group = "editor", guideKey = "TABLE_SHOW_COLUMN_HEADER",
		label = L.TABLE_SHOW_COLUMN_HEADER, desc = L.TABLE_SHOW_COLUMN_HEADER_DESC, order = 201,
		getValue = function() return not model:Draft().hideHeader end,
		setValue = function(value) model:Draft().hideHeader = not value or nil; Refresh() end })
	controls.dropdown(page, { id = "table.wrap", group = "editor", guideKey = "TABLE_TEXT_DISPLAY", label = L.TABLE_TEXT_DISPLAY, desc = L.TABLE_TEXT_DISPLAY_DESC, order = 205,
		visibleWhen = function() return not IsTagsColumn() and model:CanWrap(model:EditorColumn()) end,
		list = { truncate = L.TABLE_TEXT_TRUNCATE, wrap = L.TABLE_TEXT_WRAP }, orderList = { "truncate", "wrap" },
		getValue = GetWrapMode, setValue = SetWrapMode })
	controls.dropdown(page, { id = "table.tagsWrap", group = "editor", guideKey = "TABLE_TAG_LAYOUT", label = L.TABLE_TAG_LAYOUT, desc = L.TABLE_TAG_LAYOUT_DESC, order = 205,
		visibleWhen = IsTagsColumn,
		list = { truncate = L.TABLE_TAG_LAYOUT_SINGLE_LINE, wrap = L.TABLE_TAG_LAYOUT_WRAP }, orderList = { "truncate", "wrap" },
		getValue = GetWrapMode, setValue = SetWrapMode })
	controls.checkbox(page, { id = "table.autoWidth", group = "editor", guideKey = "TABLE_AUTO_WIDTH",
		label = L.TABLE_AUTO_WIDTH, desc = L.TABLE_AUTO_WIDTH_DESC, order = 204,
		getValue = function() return model:Draft().autoWidth == true end,
		setValue = function(value) model:Draft().autoWidth = value or nil; Refresh() end })
	controls.dropdown(page, { id = "table.alignment", group = "editor", guideKey = "TABLE_COLUMN_ALIGNMENT",
		label = L.TABLE_COLUMN_ALIGNMENT, desc = L.TABLE_COLUMN_ALIGNMENT_DESC, order = 206,
		list = { LEFT = L.SETTINGS_ALIGN_LEFT, CENTER = L.SETTINGS_ALIGN_CENTER, RIGHT = L.SETTINGS_ALIGN_RIGHT },
		orderList = { "LEFT", "CENTER", "RIGHT" },
		getValue = function() return model:GetAlignment(model:Draft()) end,
		setValue = function(value) model:Draft().alignment = value; Refresh() end })
	controls.dropdown(page, { id = "table.font", group = "editor", guideKey = "TABLE_COLUMN_FONT",
		label = L.TABLE_COLUMN_FONT_FACE, desc = L.TABLE_COLUMN_FONT_DESC, order = 207, visibleWhen = CanStyle,
		listFunc = function()
			local options, order = { [""] = L.TABLE_COLUMN_FONT_DEFAULT }, { "" }
			local font = model:Draft().font
			for _, name in ipairs(BFL.FontManager and BFL.FontManager:GetFontNames() or {}) do
				options[name] = name
				order[#order + 1] = name
			end
			if font and not options[font] then
				options[font] = font
				order[#order + 1] = font
			end
			return options, order
		end,
		getValue = function() return model:Draft().font or "" end,
		setValue = function(value) model:Draft().font = value ~= "" and value or nil; Refresh() end })
	controls.dropdown(page, { id = "table.fontSize", group = "editor", guideKey = "TABLE_COLUMN_FONT_SIZE",
		label = L.TABLE_COLUMN_FONT_SIZE, desc = L.TABLE_COLUMN_FONT_SIZE_DESC, order = 208, visibleWhen = CanStyle,
		listFunc = function() return model:FontSizeChoices() end,
		getValue = function() return model:Draft().fontSize or "default" end,
		setValue = function(value) model:Draft().fontSize = tonumber(value); Refresh() end })
	controls.fontFlags(page, { id = "table.fontFlags", group = "editor", guideKey = "SETTINGS_FONT_FLAGS",
		label = L.SETTINGS_FONT_FLAGS, desc = L.TABLE_COLUMN_FONT_FLAGS_DESC, order = 209, visibleWhen = CanStyle })
	controls.color(page, { id = "table.fontColor", group = "editor", guideKey = "SETTINGS_FONT_COLOR",
		label = L.SETTINGS_FONT_COLOR, desc = L.TABLE_COLUMN_FONT_COLOR_DESC, order = 210, visibleWhen = CanStyle })
	controls.button(page, { id = "table.duplicate", group = "editor", label = L.TABLE_DUPLICATE, buttonText = L.TABLE_DUPLICATE, order = 215,
		onClick = function() model:CreateColumn(true); Focus("table.title") end })
	controls.input(page, { id = "table.title", group = "editor", guideKey = "TABLE_HEADING", label = L.TABLE_HEADING, maxChars = 80, inputWidth = 280, order = 220,
		visibleWhen = IsCustom, getValue = function() return model:Draft().title or "" end,
		setValue = function(value) model:Draft().title = value; Refresh() end })
	controls.input(page, { id = "table.format", group = "editor", guideKey = "TABLE_FORMAT", label = L.TABLE_FORMAT, desc = L.TABLE_FORMAT_HELP, maxChars = 500, inputWidth = 320, order = 230,
		visibleWhen = IsCustom, getValue = function() return model:Draft().format or "" end,
		setValue = function(value) model:Draft().format = value; Refresh() end })
	controls.dropdown(page, { id = "table.token", group = "editor", label = L.TABLE_INSERT_FIELD, order = 240, visibleWhen = IsCustom,
		getDescription = function()
			if model.editorView == "friends" then return L.TABLE_FORMAT_HELP .. "\n" .. L.SETTINGS_FORMAT_GAME_TOKENS end
			return L.TABLE_FORMAT_HELP
		end,
		listFunc = function()
			local options, order = {}, {}
			for _, id in ipairs(model:FieldOrder(model.editorView)) do options[id] = model:Label(id) .. " (%" .. id .. "%)"; order[#order + 1] = id end
			if model.editorView == "friends" then
				for _, id in ipairs({ "battletag", "activity", "accounts", "games" }) do
					options[id] = "%" .. id .. "%"; order[#order + 1] = id
				end
			end
			return options, order
		end,
		getValue = function() return model.lastToken or "name" end,
		setValue = function(id) model.lastToken = id; model:Draft().format = (model:Draft().format or "") .. "%" .. id .. "%"; Refresh() end })
	controls.dropdown(page, { id = "table.sortfield", group = "editor", guideKey = "TABLE_SORT_FIELD", label = L.TABLE_SORT_FIELD, order = 250, visibleWhen = IsCustom,
		listFunc = function()
			local options, order = { text = L.TABLE_DISPLAYED_TEXT, none = L.SORT_NONE }, { "text", "none" }
			for _, id in ipairs(model:FieldOrder(model.editorView)) do options[id] = model:Label(id); order[#order + 1] = id end
			return options, order
		end,
		getValue = function() return model:Draft().sortField or "text" end,
		setValue = function(id) model:Draft().sortField = id; Refresh() end })
	controls.hint(page, "editor", "table.validation", L.TABLE_FORMAT_HELP, 260, nil, function()
		return IsCustom() and not model:ValidateFormat(model.editorView, model:Draft().format or "")
	end)
	controls.button(page, { id = "table.apply", group = "editor", label = L.TABLE_APPLY, buttonText = APPLY, order = 270,
		isEnabled = function()
			local draft = model:Draft()
			local column = model:EditorColumn()
			if IsCustom() and not (draft.title and draft.title:match("%S")
				and model:ValidateFormat(model.editorView, draft.format or "")) then return false end
			return draft.hideHeader ~= column.hideHeader or (draft.wrap == true) ~= (column.wrap == true)
				or draft.autoWidth ~= column.autoWidth or model:GetAlignment(draft) ~= model:GetAlignment(column)
				or not model:SameColumnFont(draft, column) or draft.title ~= column.title
				or draft.format ~= column.format or draft.sortField ~= column.sortField
		end,
		onClick = function() model:ApplyDraft() end })
	controls.button(page, { id = "table.discard", group = "editor", label = L.TABLE_DISCARD, buttonText = CANCEL, order = 280,
		onClick = function() model.drafts[model.editorView .. ":" .. model:EditorColumn().id] = nil; Refresh() end })
	app:RegisterControl(page, { id = "table.preview", groupID = "editor", groupTitle = L.TABLE_EDIT_COLUMN,
		type = "custom", label = L.TABLE_PREVIEW, order = 290, trackCustomized = false,
		getHeight = function() return 100 end, render = function(parent) return model:RenderPreview(parent) end })
end

function TableSettings:IsEditorVisible()
	local ui = BFL:GetModule("FriendsUI")
	local review = BFL:GetModule("LegacySettingsReview")
	return self.parent and self.parent:IsVisible() and ui and ui:IsTableActive()
		and (not review or not review.active or review.route == "table")
end

function TableSettings:RequestRefresh(view)
	local model = BFL:GetModule("TableView")
	if self.building or not self.collectRows or (view and view ~= model.editorView) then return end
	self.pendingRefresh = true
	if self.refreshTimer or not self:IsEditorVisible() then return end
	self.refreshTimer = C_Timer.NewTimer(0, function()
		self.refreshTimer = nil
		if self:IsEditorVisible() then self:RefreshEditor() end
	end)
end

function TableSettings:RefreshEditor(initial)
	self.building, self.pendingRefresh = true, nil
	local previewHeight = self.previewRow and self.previewRow:GetHeight()
	local rows = {}
	self.focusRows = {}
	self.collectRows(rows, initial)
	local frames, first = self.frames, self.first
	local layoutChanged = #frames ~= first + #rows - 1
	for index, row in ipairs(rows) do
		local slot = first + index - 1
		if frames[slot] ~= row then layoutChanged = true end
		frames[slot] = row
	end
	for index = #frames, first + #rows, -1 do frames[index] = nil end
	if not initial and (layoutChanged or self.previewRow:GetHeight() ~= previewHeight) then
		self.onLayoutChanged()
	end

	self.building = nil
	local model = BFL:GetModule("TableView")
	local focus = model.editorFocus and self.focusRows[model.editorFocus]
	model.editorFocus = nil
	if focus then
		if self.focusTimer then self.focusTimer:Cancel() end
		self.focusTimer = C_Timer.NewTimer(0, function()
			self.focusTimer = nil
			local review = BFL:GetModule("LegacySettingsReview")
			if self:IsEditorVisible() and review and review.active then review:Focus(focus) end
		end)
	end
end

function TableSettings:Build(parent, frames, onLayoutChanged)
	local model, components = BFL:GetModule("TableView"), BFL.SettingsComponents
	local ui = BFL:GetModule("FriendsUI")
	if self.refreshTimer then self.refreshTimer:Cancel(); self.refreshTimer = nil end
	if not (model and components and ui and ui:IsTableActive()) then
		return
	end
	if self.parent ~= parent then
		if self.preview then self.preview:Release(); self.preview = nil end
		self.parent, self.previewRow = parent, nil
		if not parent.BFL_TableSettingsCollectRows then
			parent.BFL_TableSettingsCollectRows = self:CreateControls(parent, model, components, ui)
		end
		self.collectRows = parent.BFL_TableSettingsCollectRows
		if not parent.BFL_TableSettingsShowHook then
			parent.BFL_TableSettingsShowHook = true
			parent:HookScript("OnShow", function(owner)
				if self.parent == owner and self.pendingRefresh then self:RequestRefresh() end
			end)
		end
	end
	self.frames, self.first, self.onLayoutChanged = frames, #frames + 1, onLayoutChanged
	self:RefreshEditor(true)
end

function TableSettings:CreateControls(parent, model, components, ui)
	local collectors = {}
	local function Mark(row, data)
		local description = data.getDescription and data.getDescription() or data.desc or BFL.L.TABLE_STYLE_DESC
		row.BFL_LegacyRoute = "table"
		row.BFL_SettingHelpKey = data.guideKey
		row.BFL_SettingDescriptions = { description }
		if row.SetTooltip then row:SetTooltip(data.label, description) end
		return row
	end
	local function Append(frames, row, id)
		if id then self.focusRows[id] = row end
		if not row:IsShown() then row:Show() end
		frames[#frames + 1] = row
	end
	local function Track(data, build, update)
		local row
		collectors[#collectors + 1] = function(frames, initial)
			if data.visibleWhen and not data.visibleWhen() then
				if row and row:IsShown() then row:Hide() end
				return
			end
			if not row then row = Mark(build(), data) end
			if update then row = update(row, initial) or row end
			Append(frames, row, data.id)
		end
	end
	local function DropDown(_, data)
		local entries, selected
		local function GetEntries()
			local options, order = data.list, data.orderList
			if data.listFunc then options, order = data.listFunc() end
			local result = { labels = {}, values = {} }
			for index, id in ipairs(order or {}) do
				result.values[index], result.labels[index] = id, options[id]
			end
			return result
		end
		local function Build()
			return components:CreateDropdown(parent, data.label, entries,
				function(value) return data.getValue() == value end, data.setValue, 230)
		end
		Track(data, function()
			entries, selected = GetEntries(), data.getValue()
			return Build()
		end, function(row)
			if data.listFunc then
				local current = GetEntries()
				local changed = #current.values ~= #entries.values
				for index, id in ipairs(current.values) do
					if id ~= entries.values[index] or current.labels[index] ~= entries.labels[index] then
						changed = true
						break
					end
				end
				if changed then
					-- The dropdown's generator already reads these option arrays.
					for index = #entries.values, #current.values + 1, -1 do
						entries.values[index], entries.labels[index] = nil, nil
					end
					for index, id in ipairs(current.values) do
						entries.values[index], entries.labels[index] = id, current.labels[index]
					end
					selected = nil
					if data.getDescription then Mark(row, data) end
				end
			end
			local value = data.getValue()
			if selected ~= value then
				selected = value
				for index, id in ipairs(entries.values) do
					if id == value then
						BFL.SetDropdownText(row.DropDown, entries.labels[index])
						break
					end
				end
			end
		end)
	end
	local function Button(_, data)
		local enabled
		Track(data, function()
			local button = components:CreateButton(parent, data.label, data.onClick, data.desc)
			local textWidth = button:GetFontString():GetUnboundedStringWidth()
			button:SetWidth(math.max(button:GetWidth(), math.ceil(textWidth) + 32))
			return button
		end, data.isEnabled and function(row)
			local current = data.isEnabled() == true
			if current ~= enabled then row:SetEnabled(current); enabled = current end
		end)
	end
	local function Reorder(_, data)
		local rows, byID, freeRows = {}, {}, {}
		local heading = CreateFrame("Frame", nil, parent)
		heading:SetHeight(24)
		heading:SetPoint("LEFT", 20, 0); heading:SetPoint("RIGHT", -20, 0)
		heading.text = heading:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlightSmall")
		heading.text:SetText(SHOW)
		heading.Divider = heading:CreateTexture(nil, "BACKGROUND")
		heading.Divider:SetPoint("BOTTOMLEFT"); heading.Divider:SetPoint("BOTTOMRIGHT"); heading.Divider:SetHeight(1)
		heading.Divider:SetColorTexture(0.36, 0.36, 0.36, 0.45)
		heading.BFL_SearchLabels = { data.label }
		Mark(heading, data)
		local drag, ghost
		local function UpdateTarget()
			local _, cursorY = GetCursorPosition()
			drag.target = nil
			for _, row in ipairs(rows) do
				local over = not drag.target and BFL:IsRegionMouseOver(row)
				row.marker:SetShown(over)
				if over then
					local _, centerY = row:GetCenter()
					drag.target = row.entry.id
					drag.after = cursorY / row:GetEffectiveScale() < centerY
					local edge = drag.after and "BOTTOM" or "TOP"
					row.marker:ClearAllPoints()
					row.marker:SetPoint("LEFT", row, edge .. "LEFT", 0, 0)
					row.marker:SetPoint("RIGHT", row, edge .. "RIGHT", 0, 0)
				end
			end
		end
		local function Stop(cancel)
			if not drag then return end
			if not cancel then UpdateTarget() end
			local pending = drag
			drag = nil
			pending.handle:SetScript("OnUpdate", nil)
			pending.row:SetAlpha(1)
			if ghost then ghost:Hide() end
			for _, row in ipairs(rows) do row.marker:Hide() end
			if not cancel then data.moveEntry(pending.source, pending.target, pending.after) end
		end
		local function CreateRow(entry)
			local row
			row = components:CreateCheckbox(parent, entry.name, entry.visible,
				function(value) data.entryToggle.setValue(row.entry.id, row.entry, value) end)
			row:SetHeight(42)
			row.Label:ClearAllPoints(); row.Label:SetPoint("LEFT", 54, 0); row.Label:SetPoint("RIGHT", -180, 0)
			row.handleText = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontDisableSmall")
			row.handleText:SetPoint("LEFT", 4, 0); row.handleText:SetText(":::")
			row.Order = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontDisableSmall")
			row.Order:SetPoint("LEFT", 26, 0); row.Order:SetWidth(20); row.Order:SetJustifyH("RIGHT")
			row.Highlight = row:CreateTexture(nil, "BACKGROUND")
			row.Highlight:SetAllPoints(); row.Highlight:Hide()
			row.Divider = row:CreateTexture(nil, "BACKGROUND")
			row.Divider:SetPoint("BOTTOMLEFT"); row.Divider:SetPoint("BOTTOMRIGHT"); row.Divider:SetHeight(1)
			row.Divider:SetColorTexture(0.22, 0.22, 0.22, 0.45)
			row.marker = row:CreateTexture(nil, "OVERLAY")
			row.marker:SetHeight(2)
			row.marker:Hide()
			local handle = CreateFrame("Button", nil, row)
			handle:SetPoint("TOPLEFT"); handle:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -180, 0)
			handle:RegisterForDrag("LeftButton")
			handle.BFL_SkipSkin = true
			handle:SetScript("OnEnter", function() row.Highlight:Show(); local enter = row:GetScript("OnEnter"); if enter then enter(row) end end)
			handle:SetScript("OnLeave", function() row.Highlight:Hide(); local leave = row:GetScript("OnLeave"); if leave then leave(row) end end)
			handle:SetScript("OnClick", function()
				model.editorID = row.entry.id
				model.editorFocus = "table.selected"
				self:RequestRefresh()
			end)
			handle:SetScript("OnDragStart", function()
				Stop(true)
				drag = { source = row.entry.id, row = row, handle = handle }
				row:SetAlpha(0.25)
				ghost = self.columnGhost or model:CreateColumnGhost(model:FindReadColumn(model.editorView, row.entry.id), 200)
				self.columnGhost = ghost
				BFL:GetModule("FriendsUI"):StyleModernWhoHeader(ghost)
				ghost:SetText(row.entry.name); ghost:Show(); model:PositionColumnGhost(ghost)
				handle:SetScript("OnUpdate", function()
					model:PositionColumnGhost(ghost)
					UpdateTarget()
				end)
			end)
			handle:SetScript("OnDragStop", function() Stop(false) end)
			handle:SetScript("OnHide", function() Stop(true) end)
			row.handle, row.actionButtons = handle, {}
			for i, action in ipairs(data.rowActions) do
				local button = components:CreateButton(row, action.label, function()
					if row.entry then action.onClick(row.entry.id, row.entry) end
				end)
				local width = math.max(62, math.min(110, button:GetFontString():GetStringWidth() + 20))
				button:SetSize(width, 24)
				row.actionButtons[i] = button
			end
			return Mark(row, { label = entry.name, desc = BFL.L.TABLE_HEADER_HELP })
		end

		local function UpdateActions(row, entry)
			-- The NEW column moves the checkbox. Keep each action attached to
			-- its neighbour even when the editor refreshes without a full layout.
			local anchor = row.checkBox
			for i, action in ipairs(data.rowActions) do
				local button = row.actionButtons[i]
				local shown = not action.visibleWhen or action.visibleWhen(entry, entry.id)
				button:SetShown(shown)
				if shown then
					button:ClearAllPoints()
					button:SetPoint("RIGHT", anchor, "LEFT", -5, 0)
					anchor = button
				end
			end
			row.Label:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
			row.handle:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMLEFT", -8, 0)
		end
		collectors[#collectors + 1] = function(frames)
			Append(frames, heading, data.id)
			local accent = ui:GetModernThemeColors().accent
			local entries = data.getEntries()
			local present, visibleCount = {}, 0
			for _, entry in ipairs(entries) do
				present[entry.id] = true
				if entry.visible then visibleCount = visibleCount + 1 end
			end
			for id, row in pairs(byID) do
				if not present[id] then
					row:Hide()
					row.entry = nil
					byID[id] = nil
					freeRows[#freeRows + 1] = row
				end
			end
			for index, entry in ipairs(entries) do
				local row = byID[entry.id]
				if not row then
					row = table.remove(freeRows) or CreateRow(entry)
					byID[entry.id] = row
				end
				if not row.entry or row.entry.name ~= entry.name then
					row.Label:SetText(entry.name)
					row.BFL_SearchLabels = { entry.name }
					if row.SetTooltip then row:SetTooltip(entry.name, BFL.L.TABLE_HEADER_HELP) end
				end
				if row.columnAccentR ~= accent[1] or row.columnAccentG ~= accent[2] or row.columnAccentB ~= accent[3] then
					row.Highlight:SetColorTexture(accent[1], accent[2], accent[3], 0.08)
					row.marker:SetColorTexture(accent[1], accent[2], accent[3], 1)
					row.columnAccentR, row.columnAccentG, row.columnAccentB = accent[1], accent[2], accent[3]
				end
				if (row:GetValue() == true) ~= entry.visible then row:SetValue(entry.visible) end
				local enabled = not entry.visible or visibleCount > 1
				if row.toggleEnabled ~= enabled then
					row.checkBox:SetEnabled(enabled)
					row.toggleEnabled = enabled
				end
				if row.columnOrder ~= index then row.Order:SetText(index); row.columnOrder = index end
				row.entry, rows[index] = entry, row
				UpdateActions(row, entry)
				Append(frames, row)
			end
			for index = #rows, #entries + 1, -1 do rows[index] = nil end
			local check = rows[1] and rows[1].checkBox
			local center = check and (check.BFL_SettingsCheckboxBorderInset or 4) - check:GetWidth() / 2
			if center and heading.checkCenter ~= center then
				heading.checkCenter = center
				heading.text:SetPoint("CENTER", heading, "RIGHT", center, 0)
			end
		end
	end
	local controls = {
		page = function() end,
		group = function(_, id, title)
			Track({ label = title }, function()
				return components:CreateHeader(parent, title, id == "columns" and "TABLE_COLUMNS" or "TABLE_EDIT_COLUMN")
			end)
		end,
		dropdown = DropDown, button = Button, reorder = Reorder,
		checkbox = function(_, data)
			Track(data, function()
				return components:CreateCheckbox(parent, data.label, data.getValue(), data.setValue)
			end, function(row) row:SetValue(data.getValue()) end)
		end,
		fontFlags = function(_, data)
			local adapter = {
				Get = function() return model:Draft().fontFlags end,
				Set = function(_, _, value) model:Draft().fontFlags = value end,
			}
			Track(data, function()
				local settings = BFL:GetModule("Settings")
				return settings.internals.CreateFontFlagsDropdown(parent, adapter, "fontFlags",
					function() self:RequestRefresh() end, 230, nil, true)
			end, function(row) row:RefreshFontFlagSelection() end)
		end,
		color = function(_, data)
			Track(data, function()
				return components:CreateColorPicker(parent, data.label, model:Draft().fontColor, nil, {
					tooltipTitle = data.label, tooltipDesc = data.desc,
					automaticText = BFL.L.SETTINGS_FORMAT_FIELD_COLOR_AUTOMATIC,
					resetCallback = function(row)
						model:Draft().fontColor = nil
						row:SetColor()
						self:RequestRefresh()
					end,
					captureCallbacks = function()
						local view, draft = model.editorView, model:Draft()
						local key, previous = view .. ":" .. draft.id, draft.fontColor
						local function SetColor(value)
							model:SyncDraftSource()
							if model.drafts[key] ~= draft then return end
							draft.fontColor = value
							self:RequestRefresh(view)
						end
						return function(r, g, b, a) SetColor({ r = r, g = g, b = b, a = a or 1 }) end,
							function() SetColor(previous) end
					end,
				})
			end, function(row)
				local color = model:Draft().fontColor
				if color then row:SetColor(color.r, color.g, color.b, color.a) else row:SetColor() end
			end)
		end,
		input = function(_, data)
			local view, columnID, value
			Track(data, function()
				view, columnID, value = model.editorView, model:EditorColumn().id, data.getValue()
				local row = components:CreateInput(parent, data.label, value, function(text)
					if not self.building and model.editorView == view and model:EditorColumn().id == columnID then
						data.setValue(text)
					end
				end, 280)
				row.Input:SetMaxLetters(data.maxChars or 500)
				return row
			end, function(row)
				local id, current = model:EditorColumn().id, data.getValue()
				if view ~= model.editorView or columnID ~= id or current ~= value then
					view, columnID, value = model.editorView, id, current
					row:SetValue(value)
				end
			end)
		end,
		hint = function(_, _, id, text, _, _, visible)
			Track({ id = id, label = text, visibleWhen = visible }, function() return components:CreateLabel(parent, text) end)
		end,
		refresh = function() self:RequestRefresh() end,
	}
	local previews = {}
	local app = { RegisterControl = function(_, _, data)
		Track(data, function()
			local row = CreateFrame("Frame", nil, parent)
			row:SetHeight(data.getHeight()); row:SetPoint("LEFT", 12, 0); row:SetPoint("RIGHT", -12, 0)
			return row
		end, function(row, initial)
			self.previewRow = row
			local view = model.editorView
			local preview = previews[view]
			if preview and self.preview == preview then
				preview:Update(initial)
			else
				if self.preview then self.preview:Release() end
				if preview then
					preview:Show()
				else
					preview = data.render(row)
					previews[view] = preview
				end
				self.preview = preview
			end
		end)
	end }
	RegisterControls(app, controls)
	return function(frames, initial)
		for _, collect in ipairs(collectors) do collect(frames, initial) end
	end
end
