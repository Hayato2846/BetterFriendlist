local _, BFL = ...
local Flags = BFL:RegisterModule("SettingsNewFlags", {})

local function IsTableSelectable()
	local ui = BFL:GetModule("FriendsUI")
	return ui and ui:IsTableStyleSelectable()
end

local function HasNewTheme()
	local themes = BFL:GetModule("ThemeManager")
	return themes and (themes:IsThemeAvailable("atrocity") or themes:IsThemeAvailable("msuf"))
end

local function HasClassIconStyles()
	local packs = BFL:GetModule("ClassIconPacks")
	return packs and packs:HasChoices()
end

-- Stable option IDs and introduction revisions; labels and positions are not IDs.
Flags.definitions = {
	toastOnline = { route="notifications", key="NOTIF_ONLINE", revision="3.3.0" },
	toastOffline = { route="notifications", key="NOTIF_OFFLINE", revision="3.3.0" },
	toastStyle = { route="notifications", key="NOTIF_STYLE", revision="3.3.0" },
	toastPosition = { route="notifications", key="NOTIF_POSITION", revision="3.3.0" },
	toastScale = { route="notifications", key="NOTIF_SCALE", revision="3.3.0" },
	toastDuration = { route="notifications", key="NOTIF_DURATION", revision="3.3.0" },
	toastSoundOnline = { route="notifications", key="NOTIF_SOUND_ONLINE", revision="3.3.0" },
	toastSoundOffline = { route="notifications", key="NOTIF_SOUND_OFFLINE", revision="3.3.0" },
	toastSoundQuickJoin = { route="notifications", key="NOTIF_SOUND_QUICK_JOIN", revision="3.3.0", mainline=true },
	toastEdit = { route="notifications", key="NOTIF_EDIT", revision="3.3.0" },
	toastQuickJoin = { route="notifications", key="TAB_QUICK_JOIN", revision="3.3.0", mainline=true },
	toastWidth = { route="notifications", key="NOTIF_WIDTH", revision="3.3.0" },
	toastHeight = { route="notifications", key="NOTIF_HEIGHT", revision="3.3.0" },
	toastShowIcon = { route="notifications", key="BROKER_SETTINGS_SHOW_ICON", revision="3.3.0" },
	toastBorder = { route="notifications", key="SETTINGS_THEME_CUSTOM_BORDER", revision="3.3.0" },
	toastBackground = { route="notifications", key="SETTINGS_THEME_CUSTOM_BACKGROUND", revision="3.3.0" },
	toastOpacity = { route="notifications", key="NOTIF_OPACITY", revision="3.3.0" },
	toastFormats = { route="notifications", key="NOTIF_FORMAT_SWITCH", revision="3.3.0", mainline=true },
	toastFontFlags1 = { route="notifications", key="NOTIF_FLAGS1", revision="3.3.0" },
	toastFontFlags2 = { route="notifications", key="NOTIF_FLAGS2", revision="3.3.0" },
	toastFontFlags3 = { route="notifications", key="NOTIF_FLAGS3", revision="3.3.0" },
	toastFontShadow = { route="notifications", key="SETTINGS_FONT_SHADOW", revision="3.3.0" },
	toastLine1 = { route="notifications", key="NOTIF_LINE1", revision="3.3.0" },
	toastWrap1 = { route="notifications", key="NOTIF_WRAP1", revision="3.3.0" },
	toastWrap2 = { route="notifications", key="NOTIF_WRAP2", revision="3.3.0" },
	toastWrap3 = { route="notifications", key="NOTIF_WRAP3", revision="3.3.0" },
	toastSize1 = { route="notifications", key="NOTIF_SIZE1", revision="3.3.0" },
	toastLine2 = { route="notifications", key="NOTIF_LINE2", revision="3.3.0" },
	toastSize2 = { route="notifications", key="NOTIF_SIZE2", revision="3.3.0" },
	toastLine3 = { route="notifications", key="NOTIF_LINE3", revision="3.3.0" },
	toastSize3 = { route="notifications", key="NOTIF_SIZE3", revision="3.3.0" },
	toastColor1 = { route="notifications", key="NOTIF_COLOR1", revision="3.3.0" },
	toastColor2 = { route="notifications", key="NOTIF_COLOR2", revision="3.3.0" },
	toastColor3 = { route="notifications", key="NOTIF_COLOR3", revision="3.3.0" },
	toastBorderColor = { route="notifications", key="NOTIF_BORDER_COLOR", revision="3.3.0" },
	toastBackgroundColor = { route="notifications", key="NOTIF_BG_COLOR", revision="3.3.0" },
	toastOnlineAccent = { route="notifications", key="NOTIF_ON_COLOR", revision="3.3.0" },
	toastOfflineAccent = { route="notifications", key="NOTIF_OFF_COLOR", revision="3.3.0" },
	toastQuickJoinAccent = { route="notifications", key="NOTIF_QUICK_JOIN_COLOR", revision="3.3.0", mainline=true },
	quickFilterEditor = { route="filters", key="FILTER_BUILDER_ADD_FILTER", revision="3.3.0", prerequisite="enableBetaFeatures" },
	quickFilterSmartGroup = { route="filters", key="QF_SMART_SHOW", revision="3.3.0", prerequisite="enableBetaFeatures" },
	highestGroupOnly = { route="headers", key="SETTINGS_HIGHEST_GROUP_ONLY", revision="3.2.0" },
	enableRulesetGroups = { route="headers", key="SETTINGS_RULESET_GROUPS", revision="3.2.0", forever=true },
	["enableRulesetGroups.retail"] = { route="headers", key="SETTINGS_RULESET_GROUPS", revision="3.2.1",
		mainline=true, available=function() return not BFL.IsForever end },
	tableInterfaceStyle = { route="layout", key="SETTINGS_FRIENDS_UI_STYLE", revision="3.2.0", available=IsTableSelectable },
	showInterfaceStyleSwitch = { route="layout", key="TABLE_SHOW_STYLE_SWITCH", revision="3.2.0", available=IsTableSelectable },
	showWindowLockButton = { route="layout", key="SETTINGS_SHOW_WINDOW_LOCK_BUTTON", revision="3.2.0" },
	externalThemeChoices = { route="theme", key="SETTINGS_THEME_DROPDOWN", revision="3.2.0", available=HasNewTheme },
	["knownCharacters.colors"] = { route="knownCharacters", key="KC_SPEC_COLORS", revision="3.3.0", available=function()
		local known = BFL:GetModule("KnownCharacters")
		return known and known.HasSpecCatalog and known:HasSpecCatalog()
	end },
	["knownCharacters.specs"] = { route="knownCharacters", key="KC_ENABLE", revision="3.3.0" },
	["table.columns"] = { route="table", key="TABLE_COLUMNS", revision="3.3.0" },
	["table.savedViews"] = { route="table", key="TABLE_SAVED_VIEWS", revision="3.2.0" },
	["table.classIcons"] = { route="table", key="TABLE_CLASS_ICON_STYLE", revision="3.2.0", available=HasClassIconStyles },
	["rows.classIcons"] = { route="rows", key="TABLE_CLASS_ICON_STYLE", revision="3.2.0", available=HasClassIconStyles, readKey="table.classIcons" },
	["table.wrap"] = { route="table", key="TABLE_TEXT_DISPLAY", revision="3.2.0", column="wrap" },
	["table.autoWidth"] = { route="table", key="TABLE_AUTO_WIDTH", revision="3.3.0" },
	["table.showHeader"] = { route="table", key="TABLE_SHOW_COLUMN_HEADER", revision="3.3.0" },
	["table.font"] = { route="table", key="TABLE_COLUMN_FONT", revision="3.3.0", column="font" },
	["table.fontSize"] = { route="table", key="TABLE_COLUMN_FONT_SIZE", revision="3.3.0", column="font" },
	["table.fontFlags"] = { route="table", key="SETTINGS_FONT_FLAGS", revision="3.3.0", column="font" },
	["table.fontColor"] = { route="table", key="SETTINGS_FONT_COLOR", revision="3.3.0", column="font" },
	["table.alignment"] = { route="table", key="TABLE_COLUMN_ALIGNMENT", revision="3.2.0" },
	["table.tagsWrap"] = { route="table", key="TABLE_TAG_LAYOUT", revision="3.2.0", column="tags" },
	["table.title"] = { route="table", key="TABLE_HEADING", revision="3.2.0", column="custom" },
	["table.format"] = { route="table", key="TABLE_FORMAT", revision="3.2.0", column="custom" },
	["table.sortfield"] = { route="table", key="TABLE_SORT_FIELD", revision="3.2.0", column="custom" },
	friendFormatColors = { route="rows", key="SETTINGS_FORMAT_FIELD_COLOR", revision="3.1.9", customFormat=true },
	showSelfInFriendsList = { route="rows", key="SETTINGS_SHOW_SELF", revision="3.3.0" },
	showTitleFriendAccountName = { route="rows", key="SETTINGS_SHOW_TITLE_FRIEND_ACCOUNT_NAME", revision="3.2.6", forever=true },
	useLegacyFriendTooltip = { route="rows", key="SETTINGS_LEGACY_FRIEND_TOOLTIP", revision="3.2.0", available=function()
		return BFL.CanUseModernFriendTooltip and BFL:CanUseModernFriendTooltip()
	end },
	groupHeaderBackgrounds = { route="headers", key="SETTINGS_GROUP_HEADER_BACKGROUND", revision="3.3.0" },
	showFriendLocalTime = { route="rows", key="SETTINGS_SHOW_FRIEND_LOCAL_TIME", revision="3.1.9" },
	["friendTags.dynamicTagGroupFilter"] = { route="tags", key="FRIEND_TAGS_DYNAMIC_GROUP_FILTER", revision="3.1.9" },
	fontWindowTitle = { route="windowFonts", section="SETTINGS_WINDOW_TITLE_FONT", key="SETTINGS_FONT" },
	fontSizeWindowTitle = { route="windowFonts", section="SETTINGS_WINDOW_TITLE_FONT", key="SETTINGS_FONT_SIZE_NUM" },
	fontActionButton = { route="windowFonts", section="SETTINGS_ACTION_BUTTON_FONT", key="SETTINGS_FONT" },
	fontSizeActionButton = { route="windowFonts", section="SETTINGS_ACTION_BUTTON_FONT", key="SETTINGS_FONT_SIZE_NUM" },
	enableSettingsSmoothScrolling = { route="layout", key="SETTINGS_WINDOW_SMOOTH_SCROLLING" },
	useThemedDialogs = { route="theme", key="SETTINGS_BFL_INPUT_DIALOGS" },
	hideThemeAvatar = { route="theme", key="SETTINGS_THEME_HIDE_AVATAR", themed=true },
	modernSideTabPosition = { route="friendTabs", key="SETTINGS_MODERN_TAB_POSITION", mainline=true },
	enableTertiarySort = { route="automatic", key="SETTINGS_ENABLE_TERTIARY_SORT", revision="3.1.9" },
	tertiarySort = { route="automatic", key="SORT_TERTIARY_LABEL", revision="3.1.9", prerequisite="enableTertiarySort" },
}
local REVISION = "3.1.2"

function Flags:IsAvailable(definition, review, navigation)
	if definition.mainline and not BFL.IsMainline then return false end
	if definition.forever and not BFL.IsForever then return false end
	if definition.available and not definition.available() then return false end
	if definition.route == "table" then
		local ui = BFL:GetModule("FriendsUI")
		if not (ui and ui:IsTableActive()) then return false end
		if definition.column then
			local tableView = BFL:GetModule("TableView")
			if not tableView or (tableView.HasView and not tableView:HasView(tableView.editorView)) then return false end
			local column = tableView:EditorColumn()
			if definition.column == "custom" and column.format == nil then return false end
			if definition.column == "wrap" and (column.id == "tags" or not tableView:CanWrap(column)) then return false end
			if definition.column == "tags" and column.id ~= "tags" then return false end
			if definition.column == "font" then
				if not tableView.CanStyleColumn then return false end
				if not navigation and not tableView:CanStyleColumn(column) then return false end
			end
		end
	end
	if definition.customFormat then
		local db = BFL:GetModule("DB")
		if not db or (db:Get("nameFormatPreset") ~= "custom" and db:Get("infoFormatPreset") ~= "custom") then return false end
	end
	if definition.prerequisite and not BFL:GetModule("DB"):Get(definition.prerequisite, false) then return false end
	if definition.themed then
		local theme = BFL:GetEffectiveTheme()
		if theme ~= "dark" and theme ~= "custom" and theme ~= "elvui" and theme ~= "ellesmereui" and theme ~= "atrocity" and theme ~= "msuf" then return false end
	end
	local page = BFL.LegacySettingsCatalog.pages[definition.route]
	if not page then return false end
	local _, reason = review.settings:GetLegacyTabAvailability(page[1])
	return reason ~= "client" and reason ~= "beta"
end

function Flags:IsUnread(id)
	local state = BFL:GetModule("DB"):Get("settingsNewReadState")
	local definition = self.definitions[id]
	local revision = definition.revision or REVISION
	return type(state) ~= "table" or (state[definition.readKey or id] ~= revision and state["page." .. id] ~= revision)
end

function Flags:RouteUnread(route, review)
	for id, definition in pairs(self.definitions) do
		if definition.route == route and self:IsAvailable(definition, review, true) and self:IsUnread(id) then return true end
	end
	return false
end

function Flags:SetBadge(row, shown, padding)
	row.BFL_NewBadgeShown = shown == true
	local badge = row.BFL_NewBadge
	if not badge and not shown then return 0 end
	if not badge then
		badge = BFL:GetModule("NewFeatureBadge"):Create(row)
		row.BFL_NewBadge = badge
	end
	if row.BFL_SettingsActionButton then
		badge:SetPoint("LEFT", row, "RIGHT", 3, 0)
	else
		badge:SetPoint("RIGHT", row, "RIGHT", -(padding or 0), 0)
	end
	badge:SetFrameLevel(row:GetFrameLevel() + 2)
	badge:SetShown(shown)
	return shown and 50 or 0
end

function Flags:NavigationBadge(row, text, unread)
	row.label:SetText(text)
	self:SetBadge(row, unread, row.route and 0 or 8)
	-- Child labels may extend into the badge's outer padding, up to its text.
	row.BFL_NewBadgeWidth = unread and (row.route and row.BFL_NewBadge:GetWidth() - 16 or 50) or 0
	row.label:ClearAllPoints()
	row.label:SetPoint("LEFT", row.labelInset, 0)
	row.label:SetWidth(math.max(1, row:GetWidth() - row.labelInset - 8 - row.BFL_NewBadgeWidth))
end

function Flags:LayoutRowBadge(row)
	local inset = row.BFL_NewTrailingSpace or 0
	row.BFL_NewAnchorOffsets = row.BFL_NewAnchorOffsets or setmetatable({}, { __mode = "k" })
	local regions = {}
	for _, child in ipairs({ row:GetChildren() }) do
		if child:IsObjectType("Button") or child:IsObjectType("EditBox") or child:IsObjectType("Slider")
			or child == row.DropDown or child == row.Slider or child == row.Input then
			regions[#regions + 1] = child
		end
	end
	for _, region in ipairs({ row:GetRegions() }) do
		if region:IsObjectType("FontString") then regions[#regions + 1] = region end
	end
	for _, region in ipairs(regions) do
		if region ~= row.BFL_NewBadge then
			local offsets = row.BFL_NewAnchorOffsets[region] or {}
			row.BFL_NewAnchorOffsets[region] = offsets
			for index = 1, region:GetNumPoints() do
				local point, relative, relativePoint, x, y = region:GetPoint(index)
				if relative == row and relativePoint:find("RIGHT", 1, true) then
					local old = offsets[point]
					local unchanged = old and old.relative == relative and old.relativePoint == relativePoint
						and math.abs(x - old.shifted) < 0.001 and math.abs(y - old.y) < 0.001
					local original = unchanged and old.original or x
					local shifted = original - inset
					if x ~= shifted then region:SetPoint(point, relative, relativePoint, shifted, y) end
					-- Native anchors round to floats. Remember the applied coordinates,
					-- not the Lua double, so later clicks cannot reserve the space again.
					local _, _, _, appliedX, appliedY = region:GetPoint(index)
					offsets[point] = { original = original, shifted = appliedX, y = appliedY,
						relative = relative, relativePoint = relativePoint }
				end
			end
		end
	end
end

function Flags:RefreshNavigation(review)
	self:RefreshPageAction(review)
	local catalog = BFL.LegacySettingsCatalog
	for index, category in ipairs(catalog.categories) do
		local unread
		for page=3,#category do unread = unread or self:RouteUnread(category[page], review) end
		self:NavigationBadge(review.navButtons[index], BFL.L[category[2]] or category[2], unread)
	end
	for _, row in ipairs(review.subButtons) do
		if row.route then
			self:NavigationBadge(row, BFL.L[catalog.pages[row.route][2]], self:RouteUnread(row.route, review))
		end
	end
end

function Flags:RefreshRow(row)
	local unread = false
	for _, id in pairs(row.BFL_NewSettingIDs or {}) do
		unread = unread or self:IsUnread(id)
	end
	if row.LayoutGroupOrderBadge then
		-- All groups share one option. Keep every swatch clickable, but show NEW only once.
		row:LayoutGroupOrderBadge(self:SetBadge(row, unread and row.orderIndex == 1))
		return
	end
	self:SetBadge(row, unread)
	-- Reserve one common form column on pages with new options. Controls stay
	-- aligned with their neighbours and do not jump when a badge is read.
	row.BFL_NewTrailingSpace = row.BFL_ReserveNewColumn and 50 or 0
	if not row.BFL_NewBadge and row.BFL_NewTrailingSpace == 0 then
		if row.BFL_NewLayoutBound then self:LayoutRowBadge(row) end
		return
	end
	local layout = row:GetScript("OnSizeChanged")
	if not row.BFL_NewLayoutBound or layout ~= row.BFL_NewLayoutBound then
		-- This is a BFL component row. Restore its original anchors before its
		-- own layout runs, then reserve the column once; repeated resizing must
		-- not accumulate offsets or confuse changed dropdown/slider widths.
		row:SetScript("OnSizeChanged", function(frame, ...)
			local inset = frame.BFL_NewTrailingSpace
			frame.BFL_NewTrailingSpace = 0
			self:LayoutRowBadge(frame)
			frame.BFL_NewTrailingSpace = inset
			if layout then layout(frame, ...) end
			self:LayoutRowBadge(frame)
		end)
		row.BFL_NewLayoutBound = row:GetScript("OnSizeChanged")
	end
	self:LayoutRowBadge(row)
end

function Flags:BindRow(review, row, section)
	row.BFL_NewSettingIDs = nil
	row.BFL_ReserveNewColumn = false
	for _, definition in pairs(self.definitions) do
		if definition.route == review.route and not row:IsObjectType("Button")
			and not row.BFL_SettingsExactSlots and self:IsAvailable(definition, review) then
			row.BFL_ReserveNewColumn = true
			break
		end
	end
	for slot, entry in pairs(row.BFL_SettingGuide or {}) do
		for id, definition in pairs(self.definitions) do
			if definition.route == review.route and definition.key == entry[3]
					and (not definition.section or definition.section == section) and self:IsAvailable(definition, review) then
				row.BFL_NewSettingIDs = row.BFL_NewSettingIDs or {}
				row.BFL_NewSettingIDs[slot] = id
			end
		end
	end
	self:RefreshRow(row)
	self:EnsureListener(review)
end

function Flags:MarkRead(id, review)
	if not self.definitions[id] or not self:IsUnread(id) then return end
	local old = BFL:GetModule("DB"):Get("settingsNewReadState")
	local state = {}
	for key, value in pairs(type(old)=="table" and old or {}) do state[key]=value end
	local definition = self.definitions[id]
	state[definition.readKey or id] = definition.revision or REVISION
	BFL:GetModule("DB"):Set("settingsNewReadState", state)
	for _, row in ipairs(review.controlRows or {}) do self:RefreshRow(row) end
	self:RefreshNavigation(review)
end

-- Only offer what this page actually built. A setting shared with another page
-- retains its normal readKey when edited, but acknowledgement is scoped to this page.
function Flags:PageUnread(review)
	local unread = {}
	for _, row in ipairs(review.controlRows or {}) do
		for _, id in pairs(row.BFL_NewSettingIDs or {}) do
			local definition = self.definitions[id]
			if definition and definition.route == review.route and self:IsUnread(id)
				and self:IsAvailable(definition, review) then
				unread[id] = definition.revision or REVISION
			end
		end
	end
	return unread
end

function Flags:RefreshPageAction(review)
	local button = review.readPageButton
	if not button then return end
	local show = review.active and review.route and next(self:PageUnread(review)) ~= nil
	button:SetShown(show == true)
	review.search:SetPoint("TOPRIGHT", show and -button:GetWidth() - 24 or -12, -8)
end

function Flags:MarkPageRead(review)
	if not review.active or not review.route then return end
	local unread = self:PageUnread(review)
	if not next(unread) then return end
	local db = BFL:GetModule("DB")
	local old, state = db:Get("settingsNewReadState"), {}
	for key, value in pairs(type(old) == "table" and old or {}) do state[key] = value end
	for id, revision in pairs(unread) do state["page." .. id] = revision end
	db:Set("settingsNewReadState", state)
	self.press = nil
	for _, row in ipairs(review.controlRows) do self:RefreshRow(row) end
	self:RefreshNavigation(review)
end

function Flags:ResetCurrentReadState()
	local db = BFL:GetModule("DB")
	local old, state = db:Get("settingsNewReadState"), {}
	for id, revision in pairs(type(old) == "table" and old or {}) do
		local definition = self.definitions[id] or type(id) == "string" and self.definitions[(id:gsub("^page%.", ""))]
		if not definition or (definition.revision or REVISION) ~= REVISION then state[id] = revision end
	end
	db:Set("settingsNewReadState", state)
	self.press = nil
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.active then
		for _, row in ipairs(review.controlRows or {}) do self:RefreshRow(row) end
		self:RefreshNavigation(review)
	end
end

function Flags:HandleClick(review, event, button)
	if button ~= "LeftButton" or not review.active then return end
	if not review.guideRowsByFrame then self.press=nil;return end
	if event == "GLOBAL_MOUSE_DOWN" then
		self.press = nil
		local row = review:GetHoveredGuideRow()
		local slot = row and review:GetGuideSlot(row)
		local id = slot and row.BFL_NewSettingIDs and row.BFL_NewSettingIDs[slot]
		if id then
			local x,y=GetCursorPosition()
			self.press={id=id,x=x,y=y}
		end
	else
		local press=self.press;self.press=nil
		local x,y=GetCursorPosition()
		if press and math.abs(x-press.x)<=6 and math.abs(y-press.y)<=6 then self:MarkRead(press.id, review) end
	end
end

function Flags:EnsureListener(review)
	if self.listener then return end
	local frame=CreateFrame("Frame",nil,review.frame)
	self.listener=frame
	frame:SetScript("OnEvent",function(_,event,button) self:HandleClick(review,event,button) end)
	local function Register()
		BFL.Compat.RegisterEvent(frame,"GLOBAL_MOUSE_DOWN")
		BFL.Compat.RegisterEvent(frame,"GLOBAL_MOUSE_UP")
	end
	frame:SetScript("OnShow",Register)
	frame:SetScript("OnHide",function() frame:UnregisterAllEvents();self.press=nil end)
	Register()
end
