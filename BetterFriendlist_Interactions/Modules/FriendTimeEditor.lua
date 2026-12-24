local _, BFL = ...
local Dialogs = BFL:GetModule("Dialogs")
local Components = BFL.SettingsComponents
local L = BFL.L
local FRAME_NAME = "BetterFriendlistFriendTimeEditor"
local ROW_HEIGHT = 36
local LIST_HEIGHT = 216
local NO_RESULTS = {}
local IMPORT_ERRORS = {
	invalid = "FRIEND_TIME_INVALID_TIMESTAMP",
	unsupported = "FRIEND_TIME_UNSUPPORTED_TIMESTAMP",
	missingOffset = "FRIEND_TIME_MISSING_OFFSET",
	offsetRange = "FRIEND_TIME_FIXED_INVALID",
	unknownZone = "FRIEND_TIME_UNKNOWN_ZONE",
	outsideZoneData = "FRIEND_TIME_OLD_TIMESTAMP",
	conflict = "FRIEND_TIME_IMPORT_CONFLICT",
}
local MODE_LABELS = { difference = L.FRIEND_TIME_MODE_DIFFERENCE, offset = L.FRIEND_TIME_MODE_FIXED }

local function Label(parent, font, text)
	local label = parent:CreateFontString(nil, "ARTWORK", font)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(true)
	label:SetMaxLines(0)
	label:SetText(text or "")
	return label
end

local function TopRow(parent, widget, y, left, right)
	widget:SetPoint("TOPLEFT", parent, "TOPLEFT", left or 0, -y)
	widget:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -(right or left or 0), -y)
end

local function Pair(parent, left, right)
	left:SetPoint("TOPLEFT", parent)
	left:SetPoint("RIGHT", parent, "CENTER", -4, 0)
	right:SetPoint("TOPRIGHT", parent)
	right:SetPoint("LEFT", parent, "CENTER", 4, 0)
end

local function ConfigureInput(input)
	input:SetHeight(26)
	input:SetJustifyH("LEFT")
	input:SetAutoFocus(false)
	input:SetMaxLetters(256)
end

local function CanSave(state)
	if state.remove then return true end
	local draft, saved = state.draft, state.saved
	if not draft then return false end
	return not saved or draft.kind ~= saved.kind or draft.id ~= saved.id
		or draft.minutes ~= saved.minutes or draft.mode ~= saved.mode
end

local function CancelRemoval(frame)
	if frame.state.remove then
		frame.state.remove = false
		frame.remove:SetText(L.FRIEND_TIME_REMOVE)
	end
end

local function UpdateRows(frame)
	local state = frame.state
	if not (state and state.view == "city") then return end
	local first = math.floor(frame.scroll:GetVerticalScroll() / ROW_HEIGHT) + 1
	for slot, row in ipairs(frame.rows) do
		local index = first + slot - 1
		local id = state.results[index]
		row.zoneID = id
		row:SetShown(id ~= nil)
		if id then
			row:ClearAllPoints()
			TopRow(frame.content, row, (index - 1) * ROW_HEIGHT)
			local alias = state.labels and state.labels[id]
			row.title:SetText(alias or state.zones:GetName(id))
			local context = not alias and id:match("^(.+)/[^/]+$") or id
			row.path:SetText((context:gsub("_", " "):gsub("/", " · ")))
			local offset = state.zones:GetOffset(id, state.now)
			row.time:SetText(offset and state.clock:FormatTime(state.now, offset) or "")
			row.selected:SetShown(not state.remove and state.cityEntry and id == state.cityEntry.id or false)
			row.focused:SetShown(index == state.cursor)
		end
	end
end

local function ReadSearch(frame, revealID, previewWillRenderRows)
	local state = frame.state
	if not state or state.view ~= "city" then return end
	state.zones = state.zones or state.clock:GetTimeZones()
	local term = frame.search:GetText():match("^%s*(.-)%s*$")
	state.results, state.labels = NO_RESULTS, nil
	if state.zones then state.results, state.labels = state.zones:Search(term) end
	state.cursor = nil
	local count = #state.results
	local height = count * ROW_HEIGHT
	frame.updatingCityResults = true
	frame.scroll.BFL_SettingsContentHeight = height
	frame.content:SetHeight(math.max(LIST_HEIGHT, height))
	if frame.scroll.UpdateScrollChildRect then frame.scroll:UpdateScrollChildRect() end
	local first = 0
	if revealID then
		for i, id in ipairs(state.results) do
			if id == revealID then
				first = math.min(math.max(0, height - LIST_HEIGHT), (i - 1) * ROW_HEIGHT)
				break
			end
		end
	end
	frame.scroll:SetVerticalScroll(first)
	BFL:GetModule("Settings"):UpdateLegacySettingsScrollbar(frame.scroll)
	frame.resultCount:SetText((term == "" and L.FRIEND_TIME_ALL_CITIES or L.FRIEND_TIME_MATCHING_CITIES):format(count))
	frame.resultCount:SetShown(count > 0)
	frame.timeHeading:SetShown(count > 0)
	frame.empty:SetShown(count == 0)
	frame.empty:SetText(state.zones and L.FRIEND_TIME_NO_RESULTS or L.FRIEND_TIME_DATA_MISSING)
	frame.updatingCityResults = nil
	if not previewWillRenderRows then UpdateRows(frame) end
end

local function UpdatePreview(frame)
	local state = frame.state
	if not state then return end
	local clock = state.clock
	state.now = clock:GetTimestamp()
	local own = clock:GetLocalOffset(state.now)
	state.minute, state.own = math.floor(state.now / 60), own
	local entry, detail
	if state.remove then
		detail = L.FRIEND_TIME_REMOVE_PENDING
	elseif state.view == "city" then
		entry = state.cityEntry
		if not entry then detail = L.FRIEND_TIME_SELECT_CITY end
	elseif state.view == "manual" then
		local value = frame.manualInput:GetText()
		local minutes
		if state.mode == "difference" then
			minutes = clock:GetOffsetFromDifference(value, own)
		else
			minutes = clock:GetFixedOffset(value)
		end
		if minutes ~= nil then
			entry = { kind = "offset", minutes = minutes, mode = state.mode == "difference" and "difference" or nil }
		end
		local message = state.mode == "difference" and L.FRIEND_LOCAL_TIME_INVALID or L.FRIEND_TIME_FIXED_INVALID
		frame.manualError:SetText(not entry and value:find("%S") and message or "")
	elseif state.view == "timestamp" then
		entry = state.timestampEntry
	end
	local offset = clock:ResolveOffset(entry, state.now)
	state.draft = offset and entry or nil
	frame.ownTime:SetText(clock:FormatTime(state.now, own))
	frame.friendTime:SetText(offset and clock:FormatFriendTime(state.now, offset, own) or "—")
	frame.detail:SetText(entry and (offset and clock:DescribeEntry(entry)
		or L.FRIEND_TIME_ZONE_UNAVAILABLE:format(entry.id)) or detail or "")
	frame.copy:SetShown(state.draft ~= nil)
	frame.save:SetEnabled(CanSave(state))
	UpdateRows(frame)
end

local function ReadTimestamp(frame)
	local state = frame.state
	if not state or state.view ~= "timestamp" then return end
	local value = frame.timestampInput:GetText()
	local message, errorKey = "", nil
	state.timestampEntry, state.options = nil, nil
	if value:find("%S") then
		state.timestampEntry, errorKey, state.options = state.clock:ParseTimestamp(value)
		local chosen = state.options and state.timestampChoice
		if chosen and state.options[chosen] then
			state.timestampEntry, state.options = state.options[chosen], nil
		elseif errorKey == "conflict" and state.options and state.options.expected ~= nil then
			message = L.FRIEND_TIME_IMPORT_EXPECTED:format(state.clock:FormatDifference(state.options.expected))
		elseif errorKey then
			message = L[IMPORT_ERRORS[errorKey]]
		end
	end
	frame.timestampMessage:SetText(message)
	frame.useZone:SetShown(state.options and state.options.zone ~= nil or false)
	frame.useOffset:SetShown(state.options and state.options.fixed ~= nil or false)
	frame.useZone:SetText(L.FRIEND_TIME_USE_ZONE)
	if frame.useZone:IsShown() and state.options.zone.kind == "offset" then
		frame.useZone:SetText("UTC" .. state.clock:FormatDifference(state.options.zone.minutes))
	end
	UpdatePreview(frame)
end

local function SelectCity(frame, id)
	if not (frame.state and id) then return end
	frame.state.cityEntry = { kind = "zone", id = id }
	CancelRemoval(frame)
	frame.state.cursor = nil
	frame.search:ClearFocus()
	UpdatePreview(frame)
end

local function MoveFocus(frame, delta)
	local state = frame.state
	if not state or #state.results == 0 then return end
	local scroll = frame.scroll:GetVerticalScroll()
	local current = state.cursor or (math.floor(scroll / ROW_HEIGHT) + (delta == -1 and 2 or 0))
	local index = math.max(1, math.min(#state.results, current + delta))
	local top = (index - 1) * ROW_HEIGHT
	state.cursor = index
	if top < scroll then
		frame.scroll:SetVerticalScroll(top)
	elseif top + ROW_HEIGHT > scroll + LIST_HEIGHT then
		frame.scroll:SetVerticalScroll(top + ROW_HEIGHT - LIST_HEIGHT)
	end
	UpdateRows(frame)
end

local function SetManualMode(frame, mode)
	local state = frame.state
	if not state or state.view ~= "manual" then return end
	local current = state.draft
	local value = state.values[mode]
	if value == nil and state.mode ~= mode and current and current.kind == "offset" then
		local own = mode == "difference" and state.clock:GetLocalOffset(state.clock:GetTimestamp()) or 0
		value = state.clock:FormatDifference(current.minutes - own)
	end
	state.mode = mode
	frame.manualPrompt:SetText(mode == "difference" and L.FRIEND_LOCAL_TIME_PROMPT or L.FRIEND_TIME_FIXED_PROMPT)
	BFL.SetDropdownText(frame.manualMode.DropDown, MODE_LABELS[mode])
	frame.state.values[mode] = value
	frame.settingText = true
	frame.manualInput:SetText(value or "")
	frame.settingText = nil
	UpdatePreview(frame)
end

local function SetView(frame, view, returnView)
	local state = frame.state
	state.view = view
	if returnView then state.returnView = returnView end
	frame.city:SetShown(view == "city")
	frame.manual:SetShown(view == "manual")
	frame.timestamp:SetShown(view == "timestamp")
	frame.search:ClearFocus()
	frame.manualInput:ClearFocus()
	frame.timestampInput:ClearFocus()
	if view == "city" then
		ReadSearch(frame, state.cityEntry and state.cityEntry.id, true)
		UpdatePreview(frame)
	elseif view == "manual" then
		SetManualMode(frame, state.mode)
	elseif view == "timestamp" then
		ReadTimestamp(frame)
	end
end

local function Save(frame)
	local state = frame.state
	if not (state and state.clock:IsEnabled()) then return end
	UpdatePreview(frame)
	if not CanSave(state) then return end
	if state.remove then
		if state.clock:SetEntry(state.key, nil) then frame:Hide() end
	elseif state.draft and state.clock:SetEntry(state.key, state.draft) then
		frame:Hide()
	end
end

local function RefreshAppearance(frame)
	local style = BFL:GetModule("LegacySettingsStyle")
	local theme, modern, palette = style:GetWindowStyle()
	style:SkinAuxiliaryWindow(frame, nil, frame.scroll)
	style:RefreshWindowBackground(frame, theme, modern, palette)
	-- The compact editor uses the Settings body surface without Friends window artwork.
	local backgrounds = frame.BFL_ModernSettingsBackgrounds
	if backgrounds then
		backgrounds.topFade:Hide()
		backgrounds.bottomFade:Hide()
	end
	style:SkinActions(frame.buttons, frame.search)
	style:SkinActions(nil, frame.manualInput)
	style:SkinActions(nil, frame.timestampInput)
	local engine = BFL:GetModule("SkinEngine")
	if engine and engine:IsActive() then
		BFL:GetModule("DarkTheme"):SkinSettingsControl(engine, frame.manualMode)
	end
	local border = palette and palette.border or { 1, 1, 1, 0.18 }
	for _, rule in ipairs(frame.rules) do rule:SetColorTexture(unpack(border)) end
	if palette then
		frame.previewSurface:SetColorTexture(unpack(palette.surface))
	else
		frame.previewSurface:SetColorTexture(0, 0, 0, 0.23)
	end
	local accent = palette and palette.accent or { 0.88, 0.72, 0.35 }
	for _, row in ipairs(frame.rows) do
		row.selected:SetColorTexture(accent[1], accent[2], accent[3], 0.23)
	end
end

local function Layout(frame)
	local narrow = frame:GetWidth() < 620
	local editorWidth = frame:GetWidth() - (narrow and 36 or 266)
	local previewWidth = narrow and editorWidth or 216
	frame.MainInset:ClearAllPoints()
	frame.MainInset:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -38)
	frame.MainInset:SetPoint("BOTTOM", frame.footer, "TOP", 0, narrow and 148 or 13)
	if narrow then
		frame.MainInset:SetPoint("RIGHT", frame, "RIGHT", -18, 0)
	else
		frame.MainInset:SetPoint("RIGHT", frame, "RIGHT", -248, 0)
	end
	frame.preview:ClearAllPoints()
	if narrow then
		frame.preview:SetPoint("TOPLEFT", frame.MainInset, "BOTTOMLEFT", 0, -10)
		frame.preview:SetPoint("BOTTOMRIGHT", frame.footer, "TOPRIGHT", 0, 12)
	else
		frame.preview:SetPoint("TOPLEFT", frame.MainInset, "TOPRIGHT", 14, 0)
		frame.preview:SetPoint("BOTTOMRIGHT", frame.footer, "TOPRIGHT", 0, 13)
	end
	frame.friendClock:ClearAllPoints()
	frame.ownClock:ClearAllPoints()
	if narrow then
		frame.ownClock:SetPoint("TOPLEFT", frame.preview, "TOPLEFT", 12, -34)
		frame.ownClock:SetPoint("TOPRIGHT", frame.preview, "TOP", -3, -34)
		frame.friendClock:SetPoint("TOPLEFT", frame.preview, "TOP", 3, -34)
		frame.friendClock:SetPoint("TOPRIGHT", frame.preview, "TOPRIGHT", -12, -34)
	else
		TopRow(frame.preview, frame.ownClock, 38, 12)
		TopRow(frame.preview, frame.friendClock, 99, 12)
	end
	frame.detail:ClearAllPoints()
	TopRow(frame.preview, frame.detail, narrow and 73 or 151, 12)
	frame.detail:SetWidth(previewWidth - 24)
	frame.cityIntro:SetWidth(editorWidth)
	frame.manualPrompt:SetWidth(editorWidth)
	frame.manualError:SetWidth(editorWidth)
	frame.timestampIntro:SetWidth(editorWidth)
	frame.timestampMessage:SetWidth(editorWidth)

	-- Explicit anchors keep the viewport fixed while search results and the preview update.
	frame.content:SetWidth(math.max(1, frame.scroll:GetWidth()))
end

local function CreateCityView(frame)
	local view = CreateFrame("Frame", nil, frame.MainInset)
	frame.city = view
	view:SetAllPoints()
	local title = Label(view, "BetterFriendlistFontNormalLarge", L.FRIEND_TIME_CITY_TITLE)
	TopRow(view, title, 0)
	local intro = Label(view, "BetterFriendlistFontHighlightSmall", L.FRIEND_TIME_CITY_HELP)
	TopRow(view, intro, 26)
	frame.cityIntro = intro
	frame.search = CreateFrame("EditBox", nil, view, "SearchBoxTemplate")
	ConfigureInput(frame.search)
	frame.search:SetTextInsets(16, 20, 0, 0)
	frame.search:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -9)
	frame.search:SetPoint("TOPRIGHT", intro, "BOTTOMRIGHT", 0, -9)
	if frame.search.Instructions then frame.search.Instructions:SetText(L.FRIEND_TIME_SEARCH_PROMPT) end
	frame.search:HookScript("OnTextChanged", function()
		if frame.state and not frame.settingText then ReadSearch(frame) end
	end)
	frame.search:SetScript("OnEscapePressed", function() frame:Hide() end)
	frame.search:SetScript("OnArrowPressed", function(_, key)
		if key == "UP" then MoveFocus(frame, -1) elseif key == "DOWN" then MoveFocus(frame, 1) end
	end)
	frame.search:SetScript("OnEnterPressed", function()
		local state = frame.state
		if state then
			local first = math.floor(frame.scroll:GetVerticalScroll() / ROW_HEIGHT) + 1
			SelectCity(frame, state.results[state.cursor or first])
		end
	end)

	frame.resultCount = Label(view, "BetterFriendlistFontDisableSmall")
	frame.resultCount:SetPoint("TOPLEFT", frame.search, "BOTTOMLEFT", 1, -8)
	frame.resultCount:SetHeight(15)
	local settings = BFL:GetModule("Settings")
	local modernScroll = ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar
	frame.scroll = modernScroll and settings:CreateSettingsScrollFrame(view)
		or CreateFrame("ScrollFrame", nil, view, "UIPanelScrollFrameTemplate")
	local scroll = frame.scroll
	scroll:SetPoint("TOPLEFT", frame.resultCount, "BOTTOMLEFT", -1, -5)
	scroll:SetPoint("RIGHT", view, "RIGHT", modernScroll and -14 or -25, 0)
	scroll:SetHeight(LIST_HEIGHT)
	frame.timeHeading = Label(view, "BetterFriendlistFontDisableSmall", L.FRIEND_TIME_CITY_TIME)
	frame.timeHeading:SetPoint("BOTTOMRIGHT", scroll, "TOPRIGHT", -8, 5)
	frame.content = CreateFrame("Frame", nil, scroll)
	frame.content:SetSize(1, LIST_HEIGHT)
	scroll:SetScrollChild(frame.content)
	scroll:HookScript("OnSizeChanged", function(owner, width) frame.content:SetWidth(math.max(1, width)) end)
	scroll:HookScript("OnVerticalScroll", function()
		if not frame.updatingCityResults then UpdateRows(frame) end
	end)
	local background = view:CreateTexture(nil, "BACKGROUND")
	background:SetPoint("TOPLEFT", scroll, "TOPLEFT", -2, 1)
	background:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 1, -1)
	background:SetColorTexture(0, 0, 0, 0.24)
	frame.empty = Label(view, "BetterFriendlistFontHighlightSmall")
	frame.empty:SetPoint("TOPLEFT", scroll, "TOPLEFT", 10, -13)
	frame.empty:SetPoint("RIGHT", scroll, "RIGHT", -10, 0)
	frame.rows = {}
	-- Only visible rows plus the partially visible edge row need widgets.
	for index = 1, LIST_HEIGHT / ROW_HEIGHT + 1 do
		local row = CreateFrame("Button", nil, frame.content)
		row:SetHeight(ROW_HEIGHT)
		row.selected = row:CreateTexture(nil, "BACKGROUND")
		row.selected:SetAllPoints()
		row.focused = row:CreateTexture(nil, "ARTWORK")
		row.focused:SetPoint("TOPLEFT", 0, -2)
		row.focused:SetPoint("BOTTOMLEFT", 0, 2)
		row.focused:SetWidth(2)
		row.focused:SetColorTexture(0.88, 0.72, 0.35, 1)
		local hover = row:CreateTexture(nil, "HIGHLIGHT")
		hover:SetAllPoints()
		hover:SetColorTexture(1, 1, 1, 0.10)
		row.title = Label(row, "BetterFriendlistFontHighlight")
		row.path = Label(row, "BetterFriendlistFontDisableSmall")
		row.time = Label(row, "BetterFriendlistFontHighlightSmall")
		row.title:SetPoint("TOPLEFT", 9, -4)
		row.title:SetPoint("RIGHT", -82, 0)
		row.path:SetPoint("BOTTOMLEFT", 9, 4)
		row.path:SetPoint("RIGHT", -82, 0)
		row.time:SetPoint("RIGHT", -8, 0)
		row.title:SetWordWrap(false)
		row.title:SetMaxLines(1)
		row.path:SetWordWrap(false)
		row.path:SetMaxLines(1)
		row:SetScript("OnClick", function(self) SelectCity(frame, self.zoneID) end)
		frame.rows[index] = row
	end
	local actions = CreateFrame("Frame", nil, view)
	actions:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 0, -11)
	actions:SetPoint("RIGHT", view)
	actions:SetHeight(24)
	frame.openManual = Components:CreateButton(actions, L.FRIEND_TIME_MANUAL, function()
		SetView(frame, "manual", "city")
		frame.manualInput:SetFocus()
	end)
	frame.openTimestamp = Components:CreateButton(actions, L.FRIEND_TIME_PASTE, function()
		SetView(frame, "timestamp", "city")
		frame.timestampInput:SetFocus()
	end)
	Pair(actions, frame.openManual, frame.openTimestamp)
end

local function CreateManualView(frame)
	local view = CreateFrame("Frame", nil, frame.MainInset)
	frame.manual = view
	view:SetAllPoints()
	local title = Label(view, "BetterFriendlistFontNormalLarge", L.FRIEND_TIME_MANUAL)
	TopRow(view, title, 0)
	frame.manualMode = Components:CreateDropdown(view, L.FRIEND_TIME_METHOD, {
		values = { "difference", "offset" },
		labels = { MODE_LABELS.difference, MODE_LABELS.offset },
	}, function(mode) return frame.state and frame.state.mode == mode end, function(mode)
		CancelRemoval(frame)
		SetManualMode(frame, mode)
	end, 193)
	frame.manualMode:ClearAllPoints()
	TopRow(view, frame.manualMode, 31)
	frame.manualPrompt = Label(view, "BetterFriendlistFontHighlightSmall")
	TopRow(view, frame.manualPrompt, 78)
	frame.manualInput = CreateFrame("EditBox", nil, view, "InputBoxTemplate")
	ConfigureInput(frame.manualInput)
	frame.manualInput:SetPoint("TOPLEFT", frame.manualPrompt, "BOTTOMLEFT", 6, -8)
	frame.manualInput:SetPoint("TOPRIGHT", frame.manualPrompt, "BOTTOMRIGHT", -2, -8)
	frame.manualInput:SetScript("OnTextChanged", function(box)
		local state = frame.state
		if not state or state.view ~= "manual" or frame.settingText then return end
		CancelRemoval(frame)
		state.values[state.mode] = box:GetText()
		UpdatePreview(frame)
	end)
	frame.manualInput:SetScript("OnEscapePressed", function() frame:Hide() end)
	frame.manualInput:SetScript("OnEnterPressed", function() Save(frame) end)
	frame.manualError = Label(view, "GameFontRedSmall")
	frame.manualError:SetPoint("TOPLEFT", frame.manualInput, "BOTTOMLEFT", -6, -9)
	frame.manualError:SetPoint("RIGHT", view)
	frame.backToCities = Components:CreateButton(view, L.FRIEND_TIME_FIND_CITY, function() SetView(frame, "city") end)
	frame.backToCities:SetPoint("BOTTOMLEFT", 0, 5)
	frame.backToCities:SetPoint("RIGHT", view, "CENTER", -4, 0)
	frame.manualPaste = Components:CreateButton(view, L.FRIEND_TIME_PASTE, function()
		SetView(frame, "timestamp", "manual")
		frame.timestampInput:SetFocus()
	end)
	frame.manualPaste:SetPoint("BOTTOMRIGHT", 0, 5)
	frame.manualPaste:SetPoint("LEFT", view, "CENTER", 4, 0)
end

local function ResolveTimestamp(frame, option)
	local state = frame.state
	CancelRemoval(frame)
	state.timestampChoice = option
	state.timestampEntry = state.options and state.options[option]
	state.options = nil
	frame.useZone:Hide()
	frame.useOffset:Hide()
	frame.timestampMessage:SetText("")
	frame.timestampInput:ClearFocus()
	UpdatePreview(frame)
end

local function CreateTimestampView(frame)
	local view = CreateFrame("Frame", nil, frame.MainInset)
	frame.timestamp = view
	view:SetAllPoints()
	local title = Label(view, "BetterFriendlistFontNormalLarge", L.FRIEND_TIME_PASTE)
	TopRow(view, title, 0)
	local intro = Label(view, "BetterFriendlistFontHighlightSmall", L.FRIEND_TIME_PASTE_HELP)
	TopRow(view, intro, 27)
	frame.timestampIntro = intro
	frame.timestampInput = CreateFrame("EditBox", nil, view, "InputBoxTemplate")
	ConfigureInput(frame.timestampInput)
	frame.timestampInput:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 6, -9)
	frame.timestampInput:SetPoint("TOPRIGHT", intro, "BOTTOMRIGHT", -2, -9)
	frame.timestampInput:SetScript("OnTextChanged", function()
		if not frame.state then return end
		CancelRemoval(frame)
		frame.state.timestampChoice = nil
		ReadTimestamp(frame)
	end)
	frame.timestampInput:SetScript("OnEscapePressed", function() frame:Hide() end)
	frame.timestampMessage = Label(view, "GameFontRedSmall")
	frame.timestampMessage:SetPoint("TOPLEFT", frame.timestampInput, "BOTTOMLEFT", -6, -9)
	frame.timestampMessage:SetPoint("RIGHT", view)
	frame.timestampMessage:SetHeight(42)
	frame.timestampMessage:SetJustifyV("TOP")
	local choices = CreateFrame("Frame", nil, view)
	choices:SetPoint("TOPLEFT", frame.timestampMessage, "BOTTOMLEFT", 0, -6)
	choices:SetPoint("RIGHT", view)
	choices:SetHeight(24)
	frame.useZone = Components:CreateButton(choices, L.FRIEND_TIME_USE_ZONE, function() ResolveTimestamp(frame, "zone") end)
	frame.useOffset = Components:CreateButton(choices, L.FRIEND_TIME_USE_OFFSET, function() ResolveTimestamp(frame, "fixed") end)
	Pair(choices, frame.useZone, frame.useOffset)
	frame.back = Components:CreateButton(view, BACK or L.ONBOARDING_BACK, function()
		SetView(frame, frame.state.returnView or "city")
	end)
	frame.back:SetPoint("BOTTOMLEFT", 0, 5)
	frame.back:SetWidth(134)
end

local function CreatePreview(frame, style)
	frame.preview = CreateFrame("Frame", nil, frame)
	frame.previewSurface = frame.preview:CreateTexture(nil, "BACKGROUND")
	frame.previewSurface:SetAllPoints()
	local title = Label(frame.preview, "BetterFriendlistFontNormal", L.FRIEND_TIME_PREVIEW_TITLE)
	TopRow(frame.preview, title, 11, 12)
	local rule = style:CreateRule(frame.preview)
	TopRow(frame.preview, rule, 30, 12)
	frame.rules[#frame.rules + 1] = rule
	local function CreateClock(text)
		local body = CreateFrame("Frame", nil, frame.preview)
		body:SetHeight(41)
		local caption = Label(body, "BetterFriendlistFontHighlightSmall", text)
		TopRow(body, caption, 0)
		local value = Label(body, "BetterFriendlistFontNormalLarge")
		TopRow(body, value, 16)
		return body, value
	end
	frame.ownClock, frame.ownTime = CreateClock(L.FRIEND_TIME_YOUR_TIME)
	frame.friendClock, frame.friendTime = CreateClock(L.FRIEND_TIME_THEIR_TIME)
	frame.detail = Label(frame.preview, "BetterFriendlistFontHighlightSmall")
	frame.copy = Components:CreateButton(frame.preview, L.FRIEND_TIME_COPY_TIMESTAMP, function()
		local state = frame.state
		local timestamp = state.draft and state.clock:FormatTimestamp(state.draft, state.clock:GetTimestamp())
		if timestamp then Dialogs:ShowCopy(timestamp, L.FRIEND_TIME_COPY_HINT, math.min(390, frame:GetWidth() - 70)) end
	end)
	frame.copy:SetPoint("BOTTOMLEFT", 9, 7)
	frame.copy:SetPoint("BOTTOMRIGHT", -9, 7)
end

local function CreateEditor()
	local frame = CreateFrame("Frame", FRAME_NAME, UIParent, "ButtonFrameTemplate")
	frame:Hide()
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
	if ButtonFrameTemplate_HideAttic then ButtonFrameTemplate_HideAttic(frame) end
	if frame.PortraitContainer then frame.PortraitContainer:Hide() end
	if frame.Inset then frame.Inset:Hide() end
	local title = (frame.TitleContainer and frame.TitleContainer.TitleText) or frame.TitleText
	if not title then
		title = Label(frame, "BetterFriendlistFontNormal")
		title:SetPoint("TOP", 0, -8)
	end
	frame.contactTitle = title
	title:SetText(L.MENU_FRIEND_LOCAL_TIME)
	local style = BFL:GetModule("LegacySettingsStyle")
	frame.MainInset = CreateFrame("Frame", nil, frame, "BackdropTemplate")
	frame.footer = CreateFrame("Frame", nil, frame)
	frame.footer:SetPoint("BOTTOMLEFT", 18, 12)
	frame.footer:SetPoint("BOTTOMRIGHT", -18, 12)
	frame.footer:SetHeight(27)
	frame.rules = { style:CreateRule(frame.footer) }
	TopRow(frame.footer, frame.rules[1], -7)
	frame.cancel = Components:CreateButton(frame.footer, CANCEL, function() frame:Hide() end)
	frame.save = Components:CreateButton(frame.footer, SAVE or ACCEPT, function() Save(frame) end)
	frame.remove = Components:CreateButton(frame.footer, L.FRIEND_TIME_REMOVE, function(self)
		local state = frame.state
		state.remove = not state.remove
		self:SetText(state.remove and L.FRIEND_TIME_UNDO_REMOVE or L.FRIEND_TIME_REMOVE)
		UpdatePreview(frame)
	end)
	frame.save:SetPoint("RIGHT", frame.footer)
	frame.save:SetWidth(94)
	frame.cancel:SetPoint("RIGHT", frame.save, "LEFT", -8, 0)
	frame.cancel:SetWidth(98)
	frame.remove:SetPoint("LEFT", frame.footer)
	frame.remove:SetPoint("RIGHT", frame.cancel, "LEFT", -8, 0)
	CreateCityView(frame)
	CreateManualView(frame)
	CreateTimestampView(frame)
	CreatePreview(frame, style)
	frame.buttons = { frame.cancel, frame.save, frame.remove, frame.openManual, frame.openTimestamp, frame.manualPaste,
		frame.backToCities, frame.useZone, frame.useOffset, frame.back, frame.copy }
	frame:HookScript("OnSizeChanged", Layout)
	frame:HookScript("OnHide", function()
		local state = frame.state
		frame.state = nil
		frame.contactTitle:SetText(L.MENU_FRIEND_LOCAL_TIME)
		if state and state.timer then state.timer:Cancel() end
		frame.search:ClearFocus()
		frame.manualInput:ClearFocus()
		frame.timestampInput:ClearFocus()
		frame.search:SetText("")
		frame.manualInput:SetText("")
		frame.timestampInput:SetText("")
	end)
	tinsert(UISpecialFrames, FRAME_NAME)
	return frame
end

function Dialogs:HideFriendLocalTime()
	local frame = self.friendTimeEditor
	if frame then frame:Hide() end
end

function Dialogs:RefreshFriendLocalTimeAppearance()
	local frame = self.friendTimeEditor
	if frame and frame:IsShown() then RefreshAppearance(frame) end
end

function Dialogs:ShowFriendLocalTime(key, displayName)
	local clock = BFL:GetModule("FriendLocalTime")
	if not clock:IsEnabled() or BFL:IsSecret(key) or type(key) ~= "string" or key == "" then return nil end
	local open = self.friendTimeEditor
	if open and open.state and CanSave(open.state) then
		open:Raise()
		if open.state.key ~= key and UIErrorsFrame then UIErrorsFrame:AddMessage(L.CONTACT_FINISH_EDIT, 1, 0.7, 0.2) end
		return open
	end
	self:HideFriendLocalTime()
	local frame = self.friendTimeEditor or CreateEditor()
	if not BFL:IsSecret(displayName) and type(displayName) == "string" and displayName ~= "" then
		frame.contactTitle:SetText(L.MENU_FRIEND_LOCAL_TIME .. " · " .. displayName)
	end
	self.friendTimeEditor = frame

	local width = math.min(668, UIParent:GetWidth() - 30)
	local height = width < 620 and 592 or 457
	frame:SetScale(math.min(1, (UIParent:GetHeight() - 24) / height))
	frame:SetSize(width, height)
	Layout(frame)
	RefreshAppearance(frame)
	local existing = clock:GetEntry(key)
	local state = { key = key, clock = clock, now = clock:GetTimestamp(), saved = existing, values = {}, mode = "difference" }
	frame.state = state
	frame.remove:SetText(L.FRIEND_TIME_REMOVE)
	frame.remove:SetShown(existing ~= nil)
	local view = "city"
	if existing and existing.kind == "zone" then
		state.cityEntry = existing
	elseif existing then
		view, state.mode = "manual", existing.mode or "offset"
		state.values.offset = clock:FormatDifference(existing.minutes)
		state.values.difference = clock:FormatDifference(existing.minutes - clock:GetLocalOffset(state.now))
	end
	frame:Show()
	frame:Raise()
	SetView(frame, view)
	local timer = C_Timer.NewTicker(1, function()
		if not clock:IsEnabled() then frame:Hide(); return end
		local now = clock:GetTimestamp()
		if math.floor(now / 60) ~= state.minute or clock:GetLocalOffset(now) ~= state.own then UpdatePreview(frame) end
	end)
	state.timer = timer
	return frame
end
