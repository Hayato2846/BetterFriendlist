local _, BFL = ...
local TableView = BFL:RegisterModule("TableView", { editorView = "friends", drafts = {} })
local fields = BFL.TableFields
local orders = BFL.TableFieldOrder
local hosts = {}
local readLayouts = {}
local headerHosts = setmetatable({}, { __mode = "k" })
local ACTION_GUTTER = 36
local EMPTY_GEOMETRY = {}
local COLUMN_MENU_WIDTH = ACTION_GUTTER - 4
-- Invite button and inset (24), then a 4 px gap and the state icons.
local RECENT_ALLIES_ACTION_GUTTERS = { [0] = ACTION_GUTTER, [1] = 48, [2] = 69 }
local FAVORITE_ICON = "Interface\\AddOns\\BetterFriendlist\\Icons\\star"
local FAVORITE_ICON_SIZE, FAVORITE_ICON_GAP = 12, 4
local CENTERED_COLUMNS = { status = true, game = true, class = true, faction = true, favorite = true, accountdetails = true }
local ALIGNMENTS = { LEFT = true, CENTER = true, RIGHT = true }
local ICON_ONLY = { status = true, class = true, faction = true, favorite = true }
local MIN_FONT_SIZE, MAX_FONT_SIZE = 8, 24
local MAX_COLUMN_WIDTH = 800
local GAME_ICON_SIZE, GAME_ICON_SPACING = 18, 24

function TableView:CanStyleColumn(column)
	return column ~= nil and not ICON_ONLY[column.id]
end

function TableView:HasSelfIdentityColumn()
	local name = self:FindReadColumn("friends", "name")
	local character = self:FindReadColumn("friends", "character")
	return (name and name.visible) or (character and character.visible) or false
end

function TableView:HasView(view)
	return view == "friends" or (view == "recent_allies" and BFL.HasRecentAllies == true)
end

function TableView:FontSizeChoices()
	local options, order = { default = BFL.L.TABLE_COLUMN_FONT_DEFAULT }, { "default" }
	for size = MIN_FONT_SIZE, MAX_FONT_SIZE do
		options[size] = tostring(size)
		order[#order + 1] = size
	end
	return options, order
end

function TableView:GetAlignment(column)
	return column.alignment or (CENTERED_COLUMNS[column.id] and "CENTER" or "LEFT")
end

local function AlignmentOffset(width, contentWidth, alignment, padding)
	local room = math.max(0, width - contentWidth)
	if alignment == "CENTER" then return room / 2 end
	local inset = math.min(room, padding or 0)
	return alignment == "RIGHT" and room - inset or inset
end

local function PositionCellIcon(icon, width, contentWidth, alignment)
	local x = AlignmentOffset(width, contentWidth, alignment, 5)
	if icon.tableIconX ~= x then
		icon:ClearAllPoints()
		icon:SetPoint("LEFT", x, 0)
		icon.tableIconX = x
	end
	return x
end

local function GetFavoriteNameInset(id, width, visual, hasFavoriteColumn)
	local inset = FAVORITE_ICON_SIZE + FAVORITE_ICON_GAP
	if id == "name" and visual and visual.favorite and not hasFavoriteColumn and width > 10 + inset then
		return inset
	end
	return 0
end

local function NormalizeFieldID(id)
	if BFL.IsForever and id == "realm" then return "ruleset" end
	if BFL.IsForever and id == "accountspecs" then return "accountroles" end
	if not BFL.IsForever and id == "ruleset" then return "realm" end
	return id
end

function TableView:FieldOrder(view)
	local result = {}
	for _, id in ipairs(orders[view]) do
		if not (BFL.IsForever and id == "accountspecs") then result[#result + 1] = NormalizeFieldID(id) end
	end
	return result
end

local function Safe(value, kind)
	if BFL:IsSecret(value) or (type(value) == "table" and ((canaccesstable and not canaccesstable(value))
		or (issecrettable and issecrettable(value)))) then return nil end
	if type(value) ~= kind then return nil end
	if kind == "number" and (value ~= value or value == math.huge or value == -math.huge) then return nil end
	return value
end

local function Read(record, key, kind)
	if not Safe(record, "table") then return nil end
	return Safe(record[key], kind or "string")
end

local function Text(value)
	if type(value) == "number" then return tostring(value) end
	return Safe(value, "string") and value:gsub("[\r\n]", " ") or ""
end

local function LimitText(value, limit)
	local text = Text(value)
	if #text <= limit then return text end
	while limit > 0 do
		local nextByte = text:byte(limit + 1)
		if not nextByte or nextByte < 128 or nextByte >= 192 then break end
		limit = limit - 1
	end
	return text:sub(1, limit)
end

local function NormalizeFontColor(color)
	local r, g, b = Read(color, "r", "number"), Read(color, "g", "number"), Read(color, "b", "number")
	if not (r and g and b) then return nil end
	local a = color.a
	if BFL:IsSecret(a) or (a ~= nil and not Safe(a, "number")) then return nil end
	return { r = math.max(0, math.min(1, r)), g = math.max(0, math.min(1, g)),
		b = math.max(0, math.min(1, b)), a = math.max(0, math.min(1, a or 1)) }
end

local function CopyColumnFont(target, source)
	if not TableView:CanStyleColumn(target) then return end
	local font, size = Read(source, "font"), Read(source, "fontSize", "number")
	if font and #font <= 512 and font:match("%S") and not font:find("[%c]") then target.font = font end
	if size then target.fontSize = math.max(MIN_FONT_SIZE, math.min(MAX_FONT_SIZE, math.floor(size))) end
	local flags = Read(source, "fontFlags")
	if flags == "NONE" then
		target.fontFlags = flags
	elseif flags and #flags <= 128 and BFL.FontManager then
		local normalized = BFL.FontManager:NormalizeFontFlags(flags)
		if normalized ~= "" then target.fontFlags = normalized end
	end
	target.fontColor = NormalizeFontColor(Read(source, "fontColor", "table"))
end

function TableView:SameColumnFont(left, right)
	if left.font ~= right.font or left.fontSize ~= right.fontSize or left.fontFlags ~= right.fontFlags then return false end
	local a, b = left.fontColor, right.fontColor
	return a == b or (a and b and a.r == b.r and a.g == b.g and a.b == b.b and a.a == b.a) or false
end

function TableView:Label(id)
	if BFL.IsForever and id == "charspecs" then return BFL.L.KC_CHARACTER_ROLES end
	local definition = fields[id]
	local native = { name = NAME, level = LEVEL, class = CLASS, zone = ZONE, faction = FACTION, character = CHARACTER, game = GAME }
	return native[id] or (definition and (BFL.L[definition.key] or _G[id:upper()] or id)) or id
end

function TableView:IsActive()
	local ui = BFL:GetModule("FriendsUI")
	return ui and ui.IsTableActive and ui:IsTableActive() or false
end

function TableView:DefaultLayout(view)
	local layout = { columns = {}, nextID = 1 }
	for index, id in ipairs(self:FieldOrder(view)) do
		layout.columns[index] = { id = id, visible = index <= 6 }
	end
	return layout
end

-- Imported layouts can have both account columns in either order. Keep the
-- visible role column, or use the visible spec column's position and styling.
local function RedundantAccountField(columns)
	local specsVisible = false
	for _, column in ipairs(columns) do
		local id = Read(column, "id")
		if id == "accountroles" and Read(column, "visible", "boolean") ~= false then return "accountspecs" end
		if id == "accountspecs" and Read(column, "visible", "boolean") ~= false then specsVisible = true end
	end
	return specsVisible and "accountroles" or "accountspecs"
end

function TableView:NormalizeLayout(view, value)
	if not Safe(value, "table") then return self:DefaultLayout(view) end
	local layout = { columns = {}, nextID = math.max(1, math.floor(Read(value, "nextID", "number") or 1)) }
	local seen, allowed = {}, {}
	for _, id in ipairs(self:FieldOrder(view)) do allowed[id] = true end
	local columns = Read(value, "columns", "table") or {}
	local redundant = BFL.IsForever and view == "friends" and RedundantAccountField(columns)
	for _, column in ipairs(columns) do
		local field = Read(column, "id")
		local id = field ~= redundant and NormalizeFieldID(field)
		local custom = id and id:match("^custom:(%d+)$")
		if id and not seen[id] and (allowed[id] or custom) and #layout.columns < 64 then
			local copy = { id = id, visible = Read(column, "visible", "boolean") ~= false }
			copy.hideHeader = Read(column, "hideHeader", "boolean") == true or nil
			copy.autoWidth = Read(column, "autoWidth", "boolean") == true or nil
			copy.wrap = Read(column, "wrap", "boolean") == true and self:CanWrap(copy)
			local alignment = Read(column, "alignment")
			if ALIGNMENTS[alignment] then copy.alignment = alignment end
			local width = Read(column, "width", "number")
			if width then copy.width = math.max((fields[id] and fields[id].min) or 60, math.min(MAX_COLUMN_WIDTH, math.floor(width))) end
			if custom then
				copy.title = LimitText(Read(column, "title"), 320)
				copy.format = LimitText(Read(column, "format"), 500)
				local sortField = NormalizeFieldID(Read(column, "sortField"))
				copy.sortField = (sortField == "none" or allowed[sortField]) and sortField or "text"
				layout.nextID = math.max(layout.nextID, tonumber(custom) + 1)
			end
			CopyColumnFont(copy, column)
			seen[id] = true
			layout.columns[#layout.columns + 1] = copy
		end
	end
	for _, id in ipairs(self:FieldOrder(view)) do
		if not seen[id] then layout.columns[#layout.columns + 1] = { id = id, visible = false } end
	end
	local visible = false
	for _, column in ipairs(layout.columns) do visible = visible or column.visible end
	if not visible then layout.columns[1].visible = true end
	local sort = Read(value, "sort", "table")
	if sort then
		local sortID = NormalizeFieldID(Read(sort, "id"))
		for _, column in ipairs(layout.columns) do
			if column.id == sortID and column.visible and column.sortField ~= "none" then
				layout.sort = { id = column.id, descending = Read(sort, "descending", "boolean") == true }
			end
		end
	end
	return layout
end

local function GetStoredLayouts()
	local db = BFL:GetModule("DB")
	return db and Safe(db:Get("tableLayouts"), "table")
end

local function GetSavedLayout(view)
	return Read(GetStoredLayouts(), view, "table")
end

function TableView:SyncDraftSource()
	local stored = GetStoredLayouts()
	if self.draftLayoutsSource ~= stored or self.draftProfile ~= BetterFriendlistDB then
		self.drafts = {}
		self.draftLayoutsSource, self.draftProfile = stored, BetterFriendlistDB
	end
end

local function SetStoredLayouts(db, saved)
	TableView:SyncDraftSource()
	db:Set("tableLayouts", saved)
	TableView.draftLayoutsSource = GetStoredLayouts()
end

local SPEC_FIELDS = { charspecs = true, accountspecs = true, accountroles = true }
local function HasSpecColumns(layout)
	for _, column in ipairs(layout.columns) do
		if column.visible then
			if SPEC_FIELDS[column.id] or (layout.sort and layout.sort.id == column.id and SPEC_FIELDS[column.sortField]) then return true end
			if column.format then
				for field in column.format:gmatch("%%([%w_]+)%%") do
					if SPEC_FIELDS[field:lower()] then return true end
				end
			end
		end
	end
	return false
end

-- Renderers, Settings, and open menus read the same snapshot. Writes use GetLayout or Draft.
function TableView:GetReadLayout(view)
	view = orders[view] and view or "friends"
	local saved, version = GetSavedLayout(view), BFL.SettingsVersion
	local cached = readLayouts[view]
	if not cached or cached.saved ~= saved or cached.version ~= version then
		local layout = self:NormalizeLayout(view, saved)
		local indices = {}
		for index, column in ipairs(layout.columns) do indices[column.id] = index end
		local character = layout.columns[indices.character]
		cached = {
			saved = saved, version = version, layout = layout, indices = indices,
			separateCharacter = view == "friends" and character ~= nil and character.visible,
			usesSpecs = view == "friends" and HasSpecColumns(layout),
		}
		readLayouts[view] = cached
	end
	return cached.layout, cached.separateCharacter, cached.indices
end

function TableView:UsesSpecColumns()
	self:GetReadLayout("friends")
	return readLayouts.friends.usesSpecs
end

function TableView:FindReadColumn(view, id)
	local layout, _, indices = self:GetReadLayout(view)
	local index = indices[id]
	return layout.columns[index], index
end

function TableView:GetLayout(view)
	view = orders[view] and view or "friends"
	return self:NormalizeLayout(view, GetSavedLayout(view))
end

function TableView:SaveLayout(view, layout, refreshMode, sortOnly)
	local db = BFL:GetModule("DB")
	if not db or not orders[view] then return end
	local saved = {}
	for key, value in pairs(Safe(db:Get("tableLayouts"), "table") or {}) do saved[key] = value end
	saved.version = 1
	saved[view] = self:NormalizeLayout(view, layout)
	-- A geometry-only pass reuses old cell data. Populate or discard the
	-- private fields when the first such column appears or the last disappears.
	if view == "friends" and refreshMode == "layout" and self:UsesSpecColumns() ~= HasSpecColumns(saved[view]) then
		refreshMode = nil
	end
	SetStoredLayouts(db, saved)
	self.heightGeometryCache = nil
	self:Refresh(view, refreshMode)
	local editor = not sortOnly and BFL:GetModule("TableSettings")
	if editor then editor:RequestRefresh(view) end
end

local function GetNamedViews(view)
	local db = BFL:GetModule("DB")
	local layouts = db and Read(db:Get("tableLayouts"), "namedViews", "table")
	return Read(layouts, view, "table")
end

local function NormalizeViewName(value)
	if not Safe(value, "string") then return nil end
	local name = LimitText(value, 160):match("^%s*(.-)%s*$")
	if name ~= "" and not name:find("[|%c]") then return name end
end

function TableView:SaveNamedView(view, name, previous)
	name = NormalizeViewName(name)
	if not name or not orders[view] then return false end

	local db = BFL:GetModule("DB")
	if not db then return false end
	local stored = GetNamedViews(view)
	local existing = Read(stored, name, "table")
	local old = previous and Read(stored, previous, "table")
	if (previous and not old) or (existing and name ~= previous) then return false end

	local layouts = CopyTable(Safe(db:Get("tableLayouts"), "table") or {})
	layouts.namedViews = Safe(layouts.namedViews, "table") or {}
	local named = Safe(layouts.namedViews[view], "table") or {}
	if previous then named[previous] = nil end
	named[name] = self:NormalizeLayout(view, old or self:GetLayout(view))
	layouts.namedViews[view] = named
	SetStoredLayouts(db, layouts)
	return true
end

function TableView:DeleteNamedView(view, name)
	if not orders[view] or not Read(GetNamedViews(view), name, "table") then return false end
	local db = BFL:GetModule("DB")
	local layouts = CopyTable(db:Get("tableLayouts"))
	layouts.namedViews[view][name] = nil
	SetStoredLayouts(db, layouts)
	return true
end

function TableView:LoadNamedView(view, name)
	local layout = orders[view] and Read(GetNamedViews(view), name, "table")
	if not layout then return false end

	self:SyncDraftSource()
	-- Column IDs are local to a layout. Clear drafts for the tab being replaced.
	if self.editorView == view then self.editorID = nil end
	local prefix = view .. ":"
	for key in pairs(self.drafts or {}) do
		if key:sub(1, #prefix) == prefix then self.drafts[key] = nil end
	end
	self:SaveLayout(view, layout)
	return true
end

function TableView:FindColumn(view, id)
	for index, column in ipairs(self:GetLayout(view).columns) do
		if column.id == id then return column, index end
	end
end

function TableView:CanWrap(column)
	return column and (column.format ~= nil or not (fields[column.id] and fields[column.id].iconOnly)
		and column.id ~= "status" and column.id ~= "game") or false
end

function TableView:SetWrap(view, id, wrap)
	local layout = self:GetLayout(view)
	for _, column in ipairs(layout.columns) do
		if column.id == id then
			column.wrap = wrap == true and self:CanWrap(column)
			local draft = self.drafts and self.drafts[view .. ":" .. id]
			if draft then draft.wrap = column.wrap end
		end
	end
	self:SaveLayout(view, layout)
end

function TableView:SetHeaderVisible(view, id, visible)
	local layout = self:GetLayout(view)
	for _, column in ipairs(layout.columns) do
		if column.id == id then
			column.hideHeader = not visible or nil
			local draft = self.drafts and self.drafts[view .. ":" .. id]
			if draft then draft.hideHeader = column.hideHeader end
			self:SaveLayout(view, layout, "layout")
			return
		end
	end
end

function TableView:Title(column)
	return column.title or self:Label(column.id)
end

local function HeaderTitle(column)
	return column.id == "accountdetails" and "+N" or TableView:Title(column)
end

function TableView:MoveColumn(view, sourceID, targetID, after)
	if not targetID or sourceID == targetID then return end
	local layout = self:GetLayout(view)
	local fromIndex, targetIndex
	for index, column in ipairs(layout.columns) do
		if column.id == sourceID then fromIndex = index end
		if column.id == targetID then targetIndex = index end
	end
	if not fromIndex or not targetIndex then return end
	local toIndex = targetIndex + (after and 1 or 0)
	if fromIndex < toIndex then toIndex = toIndex - 1 end
	if fromIndex == toIndex then return end
	table.insert(layout.columns, toIndex, table.remove(layout.columns, fromIndex))
	self:SaveLayout(view, layout, "layout")
end

local function FormatUsesName(column)
	return column.format and column.format:lower():find("%name%", 1, true)
end

function TableView:SetVisible(view, id, visible)
	local layout, count = self:GetLayout(view), 0
	local target, sorted
	visible = visible == true
	for _, column in ipairs(layout.columns) do
		if column.visible then count = count + 1 end
		if column.id == id then target = column end
		if layout.sort and column.id == layout.sort.id then sorted = column end
	end
	if not target or target.visible == visible then return true end
	if not visible and count <= 1 then return false end

	local clearsSort = not visible and sorted == target
	local changesNameSort = view == "friends" and id == "character" and sorted
		and (sorted.id == "name" or sorted.sortField == "name" or (sorted.sortField == "text" and FormatUsesName(sorted)))
	if clearsSort then layout.sort = nil end
	target.visible = visible
	self:SaveLayout(view, layout, (clearsSort or changesNameSort) and "sort" or "layout")
	return true
end

function TableView:ResetSort(view)
	local layout = self:GetLayout(view)
	if not layout.sort then return end
	layout.sort = nil
	self:SaveLayout(view, layout, nil, true)
end

function TableView:SetColumnWidth(view, id, width)
	local layout = self:GetLayout(view)
	for _, column in ipairs(layout.columns) do
		if column.id == id then
			local draft = self.drafts[view .. ":" .. id]
			if draft and draft.autoWidth == column.autoWidth then draft.autoWidth = nil end
			column.width, column.autoWidth = width, nil
			self:SaveLayout(view, layout, "layout")
			return
		end
	end
end

function TableView:ResetColumnWidths(view)
	local layout = self:GetLayout(view)
	for _, column in ipairs(layout.columns) do
		local draft = self.drafts[view .. ":" .. column.id]
		if draft and draft.autoWidth == column.autoWidth then draft.autoWidth = nil end
		column.width, column.autoWidth = nil, nil
	end
	self:SaveLayout(view, layout, "layout")
end

function TableView:ToggleAutoWidth(view, id)
	local layout = self:GetLayout(view)
	for _, column in ipairs(layout.columns) do
		if column.id == id then
			column.autoWidth = not column.autoWidth or nil
			local draft = self.drafts[view .. ":" .. id]
			if draft then draft.autoWidth = column.autoWidth end
			self:SaveLayout(view, layout, "layout")
			return
		end
	end
end

function TableView:ToggleSort(view, id)
	local column = self:FindColumn(view, id)
	if not column or column.sortField == "none" then return end
	local layout = self:GetLayout(view)
	local descending = layout.sort and layout.sort.id == id and not layout.sort.descending or false
	layout.sort = { id = id, descending = descending }
	self:SaveLayout(view, layout, nil, true)
end

function TableView:ValidateFormat(view, format)
	if not Safe(format, "string") or #format > 500 or format:find("[\r\n]") then return false end
	local friends = view == "friends"
	local allowed = { battletag = friends, accounts = friends, games = friends, activity = friends, ruleset = true, realm = true }
	for _, id in ipairs(self:FieldOrder(view)) do allowed[id] = true end
	for token in format:gmatch("%%([%w_]+)%%") do if not allowed[NormalizeFieldID(token:lower())] then return false, token end end
	local remainder = format:gsub("%%[%w_]+%%", ""):gsub("%%%%", "")
	return not remainder:find("%%")
end

local function RelativeTime(timestamp)
	if not timestamp or timestamp <= 0 then return "" end
	return SecondsToTime(math.max(0, GetServerTime() - timestamp), false, false, 1)
end

local function AccountSummary(record, primary, showDetails, includeGames, includeVisual)
	local accounts = includeVisual and {} or nil
	local games = includeGames and {} or nil
	local details = showDetails and {} or nil
	local seen = games and {}
	local seenAccounts = (accounts or details) and {}
	local primaryID = Read(primary, "gameAccountID", "number")
	local wow = BNET_CLIENT_WOW or "WoW"
	local gameAccounts = Read(record, "gameAccounts", "table")
	for _, account in ipairs(gameAccounts or {}) do
		local client = Read(account, "clientProgram")
		local id = Read(account, "gameAccountID", "number")
		local online = client and account.isOnline
		if client and client ~= "" and client ~= (BNET_CLIENT_APP or "App") and client ~= "CLNT" and client ~= "BSAp"
			and not BFL:IsSecret(online) and online ~= false then
			local game = BFL.GetGameName(client)
			if seen and game and not seen[game] then
				seen[game] = true
				games[#games + 1] = game
			end
			local newAccount = seenAccounts and id and id > 0 and id % 1 == 0 and not seenAccounts[id]
			if newAccount then
				seenAccounts[id] = true
			end
			if newAccount and accounts then
				-- The picker also builds invitation and character labels from these snapshots.
				accounts[#accounts + 1] = {
					clientProgram = client, gameAccountID = id, isOnline = Read(account, "isOnline", "boolean"),
					richPresence = Read(account, "richPresence"), characterName = Read(account, "characterName"), areaName = Read(account, "areaName"),
					factionName = Read(account, "factionName"), className = Read(account, "className"), classFilename = Read(account, "classFilename"),
					classID = Read(account, "classID", "number"), wowProjectID = Read(account, "wowProjectID", "number"),
					subIcon = Read(account, "subIcon"), playerGuid = Read(account, "playerGuid"),
					_previewTitleIcon = Read(account, "_previewTitleIcon", "number") or Read(account, "_previewTitleIcon"),
					realmName = Read(account, "realmName"), realmDisplayName = Read(account, "realmDisplayName"), realmID = Read(account, "realmID", "number"),
					hasRealmInfo = Read(account, "hasRealmInfo", "boolean"), isInCurrentRegion = Read(account, "isInCurrentRegion", "boolean"),
					ruleSetDisplayName = Read(account, "ruleSetDisplayName"),
					hasCompatibleRuleSetForParty = Read(account, "hasCompatibleRuleSetForParty", "boolean"),
					bflIsInvitable = Read(account, "bflIsInvitable", "boolean"), bflRestriction = Read(account, "bflRestriction", "number"),
				}
			end
			if newAccount and details and account ~= primary and (not primaryID or id ~= primaryID) then
				local label = client == wow and Read(account, "characterName") or game or BFL.L.UNKNOWN_GAME
				local area = client == wow and (BFL.GetTaleboundActivity(account) or Read(account, "areaName"))
				if area and area ~= "" then label = label .. " - " .. area end
				details[#details + 1] = label
			end
		end
	end
	return games and table.concat(games, ", ") or "", details and table.concat(details, ", ") or "", accounts,
		includeVisual and BFL.Compat.CountOnlineGameAccountsByClient(gameAccounts) or nil
end

local function WithoutTextColor(value)
	return Text(value):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
end

local function Needs(requested, field)
	return not requested or requested[field]
end

local function FillRecentContext(record, friends, projection, result, numeric, visual)
	local recent = BFL:GetModule("RecentAllies")
	local ally = recent and (projection and projection.normalizedRecent and record or recent:NormalizeAlly(record))
	if not ally then return false end

	local requested = projection and projection.fields
	local numericOnly = projection and projection.numericOnly
	local character, state, activity = ally.characterData, ally.stateData, ally.interactionData
	local private = recent:IsStreamerModeActive()
	if Needs(requested, "name") then result.name = recent:GetDisplayName(character) end
	if Needs(requested, "realm") then result.realm = not BFL.IsForever and character.realmName or "" end
	if Needs(requested, "note") then result.note = not private and activity.note or "" end
	if Needs(requested, "zone") then result.zone = state.currentLocation or "" end
	if Needs(requested, "level") then
		local level = character.level > 0 and character.level or nil
		numeric.level = level
		if not numericOnly then
			result.level = level
			if friends and friends.GetTableLevelText then result.level = friends:GetTableLevelText(level, state.isOnline) end
		end
	end
	if Needs(requested, "ruleset") and BFL.IsForever and BFL.GetWoWAccountLocation then
		result.ruleset = BFL.GetWoWAccountLocation({ clientProgram = "WoW", wowProjectID = WOW_PROJECT_ID, realmName = character.realmName }, character.realmName)
	end
	if Needs(requested, "class") then
		local class = character.classID > 0 and C_CreatureInfo and C_CreatureInfo.GetClassInfo(character.classID)
		result.class = class and class.className or ""
		if not projection then
			visual.classFile = Read(class, "classFile")
			local db = BFL:GetModule("DB")
			if class and state.isOnline and db and db:Get("colorClassNames", true) then
				local color = BFL.ClassUtils:GetClassColorByFile(class.classFile)
				if color then
					local code = "|c" .. (color.colorStr or BFL.ClassUtils:GetClassColorHex({ classFile = class.classFile, classID = character.classID }))
					result.name = code .. result.name .. "|r"
					result.class = code .. result.class .. "|r"
				end
			end
		end
	end
	if Needs(requested, "interaction") or Needs(requested, "interactiontime") then
		local last = activity.interactions[1]
		if Needs(requested, "interaction") then result.interaction = last and recent:GetInteractionText(last) or "" end
		if Needs(requested, "interactiontime") then
			numeric.interactiontime = last and last.timestamp
			if not numericOnly then result.interactiontime = last and RelativeTime(last.timestamp) or "" end
		end
	end
	if Needs(requested, "pin") then result.pin = state.pinExpirationDate and (BFL.L.TABLE_PIN or "") or "" end
	if Needs(requested, "pinexpiration") then
		numeric.pinexpiration = state.pinExpirationDate
		if not numericOnly then
			result.pinexpiration = state.pinExpirationDate and SecondsToTime(math.max(0, state.pinExpirationDate - GetServerTime()), false, false, 1) or ""
		end
	end
	if Needs(requested, "request") then
		result.request = (state.friendRequestSentThisSession or state.hasFriendRequestPending) and (BFL.L.TABLE_REQUEST or "") or ""
	end
	if Needs(requested, "status") then
		result.status = not state.isOnline and (FRIENDS_LIST_OFFLINE or "") or state.isDND and (DND or "") or state.isAFK and (AFK or "") or (FRIENDS_LIST_ONLINE or "")
	end
	return true
end

local function GetGameText(record, account, friends)
	if friends and friends.GetFormatGameName then return friends:GetFormatGameName(record) end
	if account and not BFL.CanShowGameAccount(account) then return "" end
	return BFL.GetGameName(Read(account, "clientProgram") or Read(record, "clientProgram")) or ""
end

local function FillGameFields(record, account, friends, db, connected, isBattleNet, projection, result, numeric, visual)
	local requested = projection and projection.fields
	local wantsGames = Needs(requested, "games")
	local wantsDetails = Needs(requested, "accountdetails")
	if Needs(requested, "accounts") then
		result.accounts = connected and (Read(record, "numGameAccounts", "number") or 1) or 0
	end
	if Needs(requested, "game") then result.game = connected and GetGameText(record, account, friends) or "" end
	if not connected or not isBattleNet then
		if wantsGames then result.games = connected and (result.game or GetGameText(record, account, friends)) or "" end
		return
	end
	if wantsDetails and projection and projection.numericOnly then
		local counts = BFL.Compat.CountOnlineGameAccountsByClient(Read(record, "gameAccounts", "table"))
		local count = 0
		if counts then for _, active in pairs(counts) do count = count + active end end
		if count > 1 then numeric.accountdetails = count - 1 end
		return
	end

	local detailsEnabled = wantsDetails and db and db:Get("showMultiAccountInfo", true)
	if wantsGames or detailsEnabled or not projection then
		local games, details, accounts, gameCounts = AccountSummary(record, account, detailsEnabled, wantsGames,
			not projection or projection.forWidth and Needs(requested, "game"))
		if wantsGames then result.games = games ~= "" and games or result.game or GetGameText(record, account, friends) or "" end
		if wantsDetails then result.accountdetails = details end
		visual.gameCounts, visual.accounts = gameCounts, accounts
		if accounts and #accounts > 1 then numeric.accountdetails = #accounts - 1 end
	elseif wantsDetails then
		result.accountdetails = ""
	end
end

local function FriendNameText(friends, record, separateCharacter, formattedSortKey)
	return friends and (friends.GetTableNameText and friends:GetTableNameText(record, separateCharacter, formattedSortKey)
		or friends:GetDisplayName(record)) or ""
end

local function FillFriendContext(self, record, groupId, friends, projection, result, numeric, visual)
	local requested = projection and projection.fields
	local numericOnly = projection and projection.numericOnly
	local account = Read(record, "gameAccountInfo", "table")
	local streamer = BFL.StreamerMode
	local private = friends and friends.settingsSampleStreamerMode
	if private == nil then private = streamer and streamer.IsActive and streamer:IsActive() end
	local connected = Read(record, "connected", "boolean") == true
	local isBattleNet = Read(record, "type") == "bnet"
	local db = friends and friends.settingsSampleDB or BFL:GetModule("DB")
	if Needs(requested, "name") then
		local separateCharacter = projection and projection.separateCharacter
		if not projection then
			local _, visible = self:GetReadLayout("friends")
			separateCharacter = visible
		end
		local formattedSortKey = projection and projection.forSort and streamer and (streamer.maskBattleTag or streamer.maskRealID)
		result.name = FriendNameText(friends, record, separateCharacter, formattedSortKey)
		if isBattleNet and projection and projection.forSort then
			local name = Text(result.name)
			if name:find("|K[^|]*|k") then
				local tag = not private and Read(record, "battleTag")
				local fallback = not private and (tag and tag:match("^[^#]+") or Read(record, "characterName")) or ""
				result.name = name:gsub("|K[^|]*|k", function() return fallback end)
			end
		end
	end
	if Needs(requested, "character") then
		local characterName = Read(record, "characterName")
		if not isBattleNet then characterName = characterName or Read(record, "name") end
		result.character = characterName or ""
		if result.character ~= "" and friends and friends.GetTableCharacterText then
			result.character = friends:GetTableCharacterText(record)
		end
		if result.character == "" and Read(record, "bflSelf", "boolean") and not self:FindReadColumn("friends", "name").visible then
			result.character = BFL.L.FRIENDS_SELF_LABEL
		end
	end
	if Needs(requested, "level") then
		local level = Read(record, "level", "number")
		if level == 0 then level = nil end
		numeric.level = level
		if not numericOnly then
			result.level = level
			if friends and friends.GetTableLevelText then result.level = friends:GetTableLevelText(level, connected) end
		end
	end
	if Needs(requested, "class") then
		result.class = Read(record, "className") or Read(account, "className")
		local classUtils = BFL.ClassUtils
		if classUtils and not projection then
			visual.classFile = classUtils:GetClassFileForFriend(record) or (account and classUtils:GetClassFileForFriend(account))
		end
	end
	local needsZone, needsRealm, needsRuleset = Needs(requested, "zone"), Needs(requested, "realm"), Needs(requested, "ruleset")
	local presenceArea
	if BFL.GetWoWAccountLocation and (needsRealm or needsRuleset or (needsZone and Read(account, "ruleSetDisplayName"))) then
		local location, kind, _, area, _, _, nativeLabel = BFL.GetWoWAccountLocation(
			account or record, Read(record, "realmName"), projection and projection.forSort)
		if needsRuleset then result.ruleset = kind == "ruleset" and location or "" end
		if needsRealm then result.realm = not BFL.IsForever and (kind == "realm" or nativeLabel) and location or "" end
		if nativeLabel and needsZone then
			-- An empty validated area prevents a fallback to stale raw status.
			presenceArea = area or BFL.GetGameAccountRichPresence(account or record) or ""
		end
	elseif needsRealm then
		result.realm = not BFL.IsForever and (Read(record, "realmName") or Read(account, "realmName")) or ""
	end
	if needsZone then
		local zone = (connected and BFL.GetTaleboundActivity and BFL.GetTaleboundActivity(account))
			or Read(record, "areaName") or Read(record, "area") or Read(account, "areaName")
		if presenceArea and (not zone or zone == "") then zone = presenceArea end
		result.zone = zone or ""
	end
	if Needs(requested, "faction") then
		result.faction = Read(record, "factionName")
		if not result.faction or result.faction == "" then result.faction = Read(account, "factionName") end
	end
	if not projection then
		local playerFaction = UnitFactionGroup and Safe(UnitFactionGroup("player"), "string")
		local hasFaction = result.faction == "Alliance" or result.faction == "Horde"
		local grayFaction = db and db:Get("grayOtherFaction", false) and playerFaction and hasFaction and result.faction ~= playerFaction
		local registry = BFL.IsForever and db and db:Get("grayOtherRuleset", false) and BFL:GetModule("FilterSortRegistry")
		local grayRuleset = registry and registry:IsOtherForeverRuleset(record, account,
			friends and friends.settingsSample and "PVP" or nil)
		if connected and (grayFaction or grayRuleset) then
			result.name = "|cff808080" .. WithoutTextColor(result.name) .. "|r"
			if result.character ~= "" then result.character = "|cff808080" .. WithoutTextColor(result.character) .. "|r" end
		end
	end
	if Needs(requested, "note") then result.note = not private and (Read(record, "note") or Read(record, "notes")) or "" end
	if Needs(requested, "favorite") then
		local favorite = isBattleNet and Read(record, "isFavorite", "boolean") == true
		numeric.favorite = favorite and 0 or 1
		if not numericOnly then result.favorite = favorite and (BFL.L.FILTER_BUILDER_FIELD_FAVORITE or "") or "" end
		if not projection or projection.forWidth then visual.favorite = favorite and db and db:Get("enableFavoriteIcon", true) end
	end
	if Needs(requested, "status") then
		local program = Read(account, "clientProgram")
		local mobileAFK = db and db:Get("showMobileAsAFK", false) and program == "BSAp"
		result.status = not connected and (FRIENDS_LIST_OFFLINE or "") or (Read(record, "isDND", "boolean") or Read(record, "dnd", "boolean") or Read(account, "isDND", "boolean") or Read(account, "isGameBusy", "boolean")) and (DND or "") or (mobileAFK or Read(record, "isAFK", "boolean") or Read(record, "afk", "boolean") or Read(account, "isAFK", "boolean") or Read(account, "isGameAFK", "boolean")) and (AFK or "") or (FRIENDS_LIST_ONLINE or "")
	end
	if Needs(requested, "lastonline") then
		local lastOnline = not connected and Read(record, "lastOnlineTime", "number") or nil
		numeric.lastonline = lastOnline
		if not numericOnly then result.lastonline = RelativeTime(lastOnline) end
	end
	if Needs(requested, "battletag") then
		local tag = Read(record, "battleTag") or ""
		if not (projection and projection.forSort) and streamer and streamer.IsBattleTagMasked and streamer:IsBattleTagMasked() then
			tag = streamer:MaskAccountName(tag)
		end
		result.battletag = private and (tag:match("^[^#]+") or "") or tag
	end
	if Needs(requested, "nickname") and not private then
		if friends and friends.settingsSample then
			result.nickname = Read(record, "sampleNickname")
		elseif db then
			result.nickname = db:GetNickname(Read(record, "uid") or "")
		end
	end
	if Needs(requested, "activity") then
		result.activity = connected and isBattleNet and not private
			and not BFL.ShouldHideGameActivity(record.friendLevel) and BFL.GetGameActivity(account) or ""
	end
	if Needs(requested, "game") or Needs(requested, "games") or Needs(requested, "accountdetails") or Needs(requested, "accounts") then
		FillGameFields(record, account, friends, db, connected, isBattleNet, projection, result, numeric, visual)
	end
	if not private and not (friends and friends.settingsSample) and not Read(record, "bflSelf", "boolean")
		and ((requested and (requested.charspecs or requested.accountspecs or requested.accountroles))
			or (not requested and self:UsesSpecColumns())) then
		local known = BFL:GetModule("KnownCharacters")
		local summary = known and known:GetSpecSummary(record)
		if summary then
			if Needs(requested, "charspecs") then result.charspecs = summary.charspecs end
			if Needs(requested, "accountspecs") then
				-- Keep existing %accountspecs% formats equivalent to the role column on Forever.
				result.accountspecs = BFL.IsForever and summary.accountroles or summary.accountspecs
			end
			if Needs(requested, "accountroles") then result.accountroles = summary.accountroles end
		end
	end
	if Needs(requested, "tags") then
		local tagChips = not Read(record, "bflSelf", "boolean") and BFL:GetModule("TagChips")
		local names = {}
		if tagChips then
			local renderer = friends
			if not (friends and friends.settingsSample) and Read(record, "_isMock", "boolean") and Read(record, "settingsTagDefinitions", "table") then
				renderer = { settingsSample = true, settingsCache = friends and friends.settingsCache or {} }
			end
			visual.tags = tagChips:GetVisibleRowTags(record, renderer, groupId)
			for _, tag in ipairs(visual.tags) do names[#names + 1] = tag.name end
		end
		result.tags = table.concat(names, ", ")
	end
end

function TableView:Context(view, record, groupId, friends, projection)
	local result, numeric, visual = {}, {}, {}
	if not Safe(record, "table") then return result, numeric, visual end
	friends = friends or BFL:GetModule("FriendsList")
	if view == "recent_allies" then
		if not FillRecentContext(record, friends, projection, result, numeric, visual) then return result, numeric, visual end
	else
		FillFriendContext(self, record, groupId, friends, projection, result, numeric, visual)
	end
	if result.status ~= nil then
		numeric.status = result.status == FRIENDS_LIST_OFFLINE and 3 or result.status == DND and 2 or result.status == AFK and 1 or 0
	end
	for id, value in pairs(result) do result[id] = Text(value) end
	return result, numeric, visual
end

function TableView:Cell(column, context)
	if not column.format then return context[column.id] or "" end
	local format = column.format
	if context.activity == "" and format:find("%%[Aa][Cc][Tt][Ii][Vv][Ii][Tt][Yy]%%") then
		format = BFL.WithoutGameActivity(format)
	end
	return (format:gsub("%%([%w_]+)%%", function(token) return context[token:lower()] or "" end):gsub("%%%%", "%%"))
end

local function AddFormatFields(format, requested)
	for token in format:gmatch("%%([%w_]+)%%") do requested[token:lower()] = true end
end

function TableView:Sort(view, records, groupId, normalizedRecent, friendSortKeys)
	if #records < 2 or not self:IsActive() then return end
	local layout, separateCharacter = self:GetReadLayout(view)
	if not layout.sort then return end
	local column
	for _, candidate in ipairs(layout.columns) do
		if candidate.id == layout.sort.id then column = candidate; break end
	end
	if not column then return end
	local sortField = column.sortField or column.id
	local numericOnly = column.id == "accountdetails" or (fields[sortField] and fields[sortField].numeric)
	local requested = {}
	if sortField == "text" and column.format then
		AddFormatFields(column.format, requested)
	else
		requested[sortField] = true
	end
	local projection = {
		forSort = true,
		fields = requested,
		numericOnly = numericOnly,
		normalizedRecent = normalizedRecent,
		separateCharacter = requested.name and separateCharacter,
	}
	local friends = BFL:GetModule("FriendsList")
	local intl = BFL.IntlCompat
	-- A dynamic tag group can suppress its own tag in the displayed value.
	local reusableKeys = view == "friends" and not requested.tags and friendSortKeys or nil
	local decorated = {}
	for index, record in ipairs(records) do
		local cacheRecord = reusableKeys and Safe(record, "table")
		local value = cacheRecord and reusableKeys[cacheRecord]
		if value == nil then
			local context, numeric = self:Context(view, record, groupId, friends, projection)
			if numericOnly then
				value = numeric[sortField]
			else
				local text = sortField == "text" and self:Cell(column, context) or context[sortField]
				local plain = Text(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|H.-|h(.-)|h", "%1")
				local key = intl and intl.GetSortKey and intl.GetSortKey(plain)
					or (BFL.StripAccents and BFL:StripAccents(plain) or plain:lower())
				value = key ~= "" and key or nil
			end
			-- Remember missing keys too so other groups do not recompute them.
			if cacheRecord then reusableKeys[cacheRecord] = value or false end
		end
		decorated[index] = { record = record, value = value or nil, index = index }
	end
	table.sort(decorated, function(a, b)
		if a.value == nil then return b.value == nil and a.index < b.index end
		if b.value == nil then return true end
		if a.value == b.value then return a.index < b.index end
		if layout.sort.descending then return a.value > b.value end
		return a.value < b.value
	end)
	for index, item in ipairs(decorated) do records[index] = item.record end
end

function TableView:RowHeight(db)
	db = db or BFL:GetModule("DB")
	return math.max(24, (db and db:Get("fontSizeFriendName", 12) or 12) + 8,
		(db and db:Get("fontSizeFriendInfo", 10) or 10) + 8)
end

local function ResolveGeometryFonts(geometry, renderer)
	local cache = renderer and renderer.fontCache
	local version = renderer and renderer.fontCacheVersion
	local chipVersion = BFL.FriendTagsVersion
	if geometry.fontsResolved and geometry.fontCache == cache and geometry.fontVersion == version
		and geometry.chipVersion == chipVersion then return end
	geometry.fontsResolved, geometry.fontCache, geometry.fontVersion, geometry.chipVersion = true, cache, version, chipVersion
	local manager, tagChips = BFL.FontManager, BFL:GetModule("TagChips")
	local signatures, maxSize = {}, 0
	geometry.hasFavoriteColumn, geometry.hasWrappedCells, geometry.hasSizedTags = false, false, false
	for _, entry in ipairs(geometry) do
		local column = entry.column
		local role = column.id == "name" and "name" or "info"
		local inheritedPath = cache and cache[role .. "Path"]
		local eligible = TableView:CanStyleColumn(column)
		local path, size, flags, shadow = inheritedPath, cache and cache[role .. "Size"],
			cache and cache[role .. "Outline"], cache and cache[role .. "Shadow"]
		local styled = eligible and (column.font or column.fontSize or column.fontFlags)
		if styled and column.id ~= "tags" then
			path = (column.font and manager and manager:ResolveFontPath(column.font, inheritedPath or STANDARD_TEXT_FONT))
				or inheritedPath or STANDARD_TEXT_FONT
			size, flags = column.fontSize or size or (role == "name" and 12 or 10), column.fontFlags or flags
		end
		local chipStyle, chipFontKey
		if column.id == "tags" and (styled or column.fontColor) then
			chipStyle = { font = column.font, size = column.fontSize, flags = column.fontFlags, color = column.fontColor }
		end
		entry.font = { path = path, size = size, flags = flags, shadow = shadow }
		entry.chipStyle, entry.chipHeight = chipStyle, 16
		if column.id == "tags" and tagChips and tagChips.GetTableChipGeometry and (column.wrap or styled) then
			entry.chipHeight, chipFontKey = tagChips:GetTableChipGeometry(chipStyle)
		end
		if eligible and column.id ~= "tags" and column.fontSize then maxSize = math.max(maxSize, size) end
		geometry.hasFavoriteColumn = geometry.hasFavoriteColumn or column.id == "favorite"
		geometry.hasWrappedCells = geometry.hasWrappedCells or column.wrap == true
		geometry.hasSizedTags = geometry.hasSizedTags or (chipStyle and chipStyle.size ~= nil) or false
		if column.wrap or styled then
			signatures[#signatures + 1] = table.concat({ column.id, tostring(entry.width), tostring(path),
				tostring(size), tostring(flags), tostring(chipFontKey), tostring(entry.chipHeight) }, "\001")
		end
	end
	table.sort(signatures)
	geometry.fontSignature = table.concat(signatures, "\002")
	geometry.minimumFontHeight = maxSize > 0 and maxSize + 8 or 0
end

local function ApplyCellFont(text, font)
	local path, size, flags, shadow = font.path, font.size, font.flags, font.shadow
	if not path then
		if text.tableFontPath then
			text:SetFontObject("BetterFriendlistFriendsFontNormal")
			text.tableFontPath = nil
		end
		return
	end
	if text.tableFontPath == path and text.tableFontSize == size and text.tableFontOutline == flags
		and text.tableFontShadow == shadow then return end
	if BFL.FontManager then
		BFL.FontManager:ApplyFont(text, path, size, flags ~= "NONE" and flags or "", shadow)
	end
	text.tableFontPath, text.tableFontSize, text.tableFontOutline, text.tableFontShadow = path, size, flags, shadow
end

local function GetMeasureFrame(self)
	if not self.measureFrame then
		self.measureFrame = CreateFrame("Frame", nil, UIParent)
		self.measureFrame:Hide()
	end
	return self.measureFrame
end

local function GetWidthMeasure(self, header)
	local key = header and "headerWidthMeasure" or "cellWidthMeasure"
	if not self[key] then
		local font = header and "BetterFriendlistFontHighlightSmall" or "BetterFriendlistFriendsFontNormal"
		self[key] = GetMeasureFrame(self):CreateFontString(nil, "ARTWORK", font)
	end
	return self[key]
end

local function MeasureWidth(text, value)
	value = Safe(value, "string") or Safe(value, "number")
	if not value or value == "" then return 0 end
	text:SetWidth(0)
	text:SetText(value)
	-- A FontString can lay out the native Battle.net name token.
	local width = Safe(text:GetWidth(), "number")
	text:SetText("")
	return width or 0
end

function TableView:MeasureHeaderWidth(column)
	local definition = fields[column.id]
	local title = column.hideHeader and "^" or HeaderTitle(column) .. " ^"
	return math.min(MAX_COLUMN_WIDTH, math.max(definition and definition.min or 60,
		math.ceil(MeasureWidth(GetWidthMeasure(self, true), title)) + 22))
end

function TableView:MeasureCellWidth(entry, context, visual, renderer, hasFavoriteColumn, connected)
	local column = entry.column
	local id = column.id
	local definition = fields[id]
	local db = renderer and renderer.settingsSampleDB or BFL:GetModule("DB")
	local tagChips = id == "tags" and BFL:GetModule("TagChips")
	if tagChips then
		local _, width = tagChips:LayoutCellTags(visual.tags, MAX_COLUMN_WIDTH, false, nil, nil, nil, nil, nil, entry.chipStyle)
		return (width or 0) + 10
	end
	if not self:CanStyleColumn(column) then
		return definition and definition.min or 54
	end
	if id == "game" and connected == false then return 0 end
	if id == "game" and context.game and context.game ~= "" and db and db:Get("showGameIcon", true) then
		local count = 0
		if db:Get("showMultiAccountInfo", true) then
			for _ in pairs(visual.gameCounts or EMPTY_GEOMETRY) do count = count + 1 end
		end
		return GAME_ICON_SIZE + math.max(0, count - 1) * GAME_ICON_SPACING + 10
	end
	local text = GetWidthMeasure(self, false)
	ApplyCellFont(text, entry.font)
	local value
	if id == "accountdetails" then
		local count = visual.accounts and #visual.accounts or 0
		value = count > 1 and "+" .. (count - 1) or ""
	else
		value = self:Cell(column, context)
	end
	if column.fontColor or connected == false then value = WithoutTextColor(value) end
	return MeasureWidth(text, value) + 10 + GetFavoriteNameInset(id, MAX_COLUMN_WIDTH, visual, hasFavoriteColumn)
end

function TableView:MeasureContentWidths(host, columns, layout)
	local widths, requested, geometry = {}, {}, {}
	local hasFavoriteColumn, separateCharacter = false, false
	for _, column in ipairs(layout.columns) do
		if column.visible then
			hasFavoriteColumn = hasFavoriteColumn or column.id == "favorite"
			separateCharacter = separateCharacter or column.id == "character"
		end
	end
	for _, column in ipairs(columns) do
		widths[column.id] = self:MeasureHeaderWidth(column)
		geometry[#geometry + 1] = { column = column, width = MAX_COLUMN_WIDTH }
		if column.format then
			AddFormatFields(column.format, requested)
		else
			requested[column.id] = true
		end
	end
	if requested.name and not hasFavoriteColumn then requested.favorite = true end
	if requested.game then requested.accountdetails = true end
	local provider = host.scrollBox:GetDataProvider()
	if not provider then return widths end
	local view = host.view
	local friends = BFL:GetModule("FriendsList")
	ResolveGeometryFonts(geometry, friends)
	local projection = { fields = requested, forWidth = true, normalizedRecent = true, separateCharacter = separateCharacter }
	for _, entry in provider:Enumerate() do
		local record
		if view == "friends" then
			record = Read(entry, "friend", "table")
			if not record and friends and friends.GetTableSelfRecord then
				record = friends:GetTableSelfRecord(Read(entry, "buttonType", "number"))
			end
		elseif not Read(entry, "isHeader", "boolean") and not Read(entry, "isDivider", "boolean") then
			record = Safe(entry, "table")
		end
		if record then
			local context, _, visual = self:Context(view, record, Read(entry, "groupId"), friends, projection)
			for _, measured in ipairs(geometry) do
				local id = measured.column.id
				if widths[id] < MAX_COLUMN_WIDTH then
					local width = self:MeasureCellWidth(measured, context, visual, friends, hasFavoriteColumn,
						view ~= "friends" or Read(record, "connected", "boolean") == true)
					widths[id] = math.min(MAX_COLUMN_WIDTH, math.max(widths[id], math.ceil(width)))
				end
			end
		end
	end
	return widths
end

local function CancelContentWidthUpdate(host)
	if not host.contentWidthTimer then return end
	host.contentWidthTimer:Cancel()
	host.contentWidthTimer = nil
end

function TableView:QueueContentWidthUpdate(scrollBox)
	local host = hosts[scrollBox]
	if not host or host.contentWidthTimer or not host.header:IsVisible() then return end
	local layout = self:GetReadLayout(host.view)
	for _, column in ipairs(layout.columns) do
		if column.visible and column.autoWidth then
			local timer = C_Timer.NewTimer(0, function()
				host.contentWidthTimer = nil
				if self:IsActive() and host.header:IsVisible() and not host.interactionOwner then
					self:UpdateContentWidths(host)
				end
			end)
			host.contentWidthTimer = timer
			return
		end
	end
	host.contentWidths = nil
end

function TableView:UpdateContentWidths(host)
	local layout = self:GetReadLayout(host.view)
	local columns = {}
	for _, column in ipairs(layout.columns) do
		if column.visible and column.autoWidth then columns[#columns + 1] = column end
	end
	local previous = host.contentWidths
	if #columns == 0 then host.contentWidths = nil; return end
	local widths = self:MeasureContentWidths(host, columns, layout)
	host.contentWidths = widths
	for id, width in pairs(widths) do
		if not previous or previous[id] ~= width then
			self:LayoutHost(host)
			return
		end
	end
end

function TableView:FitColumnWidth(host, column)
	if host.interactionOwner then return end
	if column.autoWidth then self:UpdateContentWidths(host); return end
	local widths = self:MeasureContentWidths(host, { column }, self:GetReadLayout(host.view))
	self:SetColumnWidth(host.view, column.id, widths[column.id])
end

function TableView:GetRowHeight(view, record, available, geometry, context, groupId, visual, renderer)
	renderer = renderer or BFL:GetModule("FriendsList")
	if not geometry then
		self.heightGeometryCache = self.heightGeometryCache or {}
		local cached = self.heightGeometryCache[view]
		if not cached or cached.available ~= available or cached.version ~= BFL.SettingsVersion then
			cached = { available = available, version = BFL.SettingsVersion, geometry = self:Geometry(view, available) }
			self.heightGeometryCache[view] = cached
		end
		geometry = cached.geometry
	end
	ResolveGeometryFonts(geometry, renderer)
	local height = math.max(self:RowHeight(renderer and renderer.settingsSampleDB), geometry.minimumFontHeight)
	if not geometry.hasWrappedCells and not geometry.hasSizedTags then return height end
	if not context then
		local numeric
		context, numeric, visual = self:Context(view, record, groupId, renderer)
	end
	local tagChips = BFL:GetModule("TagChips")
	local parts, wrapText = { geometry.fontSignature }, {}
	for _, entry in ipairs(geometry) do
		local column = entry.column
		if column.id == "tags" and tagChips and (column.wrap or (entry.chipStyle and entry.chipStyle.size)) then
			height = math.max(height, tagChips:LayoutCellTags(visual and visual.tags, entry.width - 10,
				column.wrap, nil, nil, nil, nil, nil, entry.chipStyle) + 8)
		elseif column.wrap then
			local value = self:Cell(column, context)
			if column.fontColor then value = WithoutTextColor(value) end
			local width = entry.width - GetFavoriteNameInset(column.id, entry.width, visual, geometry.hasFavoriteColumn)
			wrapText[#wrapText + 1] = { width = width, text = value, font = entry.font }
			parts[#parts + 1] = tostring(width)
			parts[#parts + 1] = value
		end
	end
	if #wrapText == 0 then return height end
	parts[#parts + 1] = tostring(height)
	local signature = table.concat(parts, "\001")
	self.heightCache = self.heightCache or setmetatable({}, { __mode = "k" })
	local cacheRecord = Safe(record, "table") and record
	local cached = cacheRecord and self.heightCache[cacheRecord]
	if cached and cached.signature == signature then return cached.height end
	if not self.measureText then
		self.measureText = GetMeasureFrame(self):CreateFontString(nil, "ARTWORK", "BetterFriendlistFriendsFontNormal")
		self.measureText:SetWordWrap(true); self.measureText:SetNonSpaceWrap(true); self.measureText:SetMaxLines(0)
	end
	local measure = self.measureText
	for _, entry in ipairs(wrapText) do
		ApplyCellFont(measure, entry.font)
		measure:SetWidth(math.max(1, entry.width - 10))
		measure:SetText(entry.text)
		height = math.max(height, math.ceil(measure:GetStringHeight()) + 8)
	end
	if cacheRecord then self.heightCache[cacheRecord] = { signature = signature, height = height } end
	return height
end

function TableView:ReleaseWindowMeasurements()
	-- Geometry and measured heights belong to the visible window. The measuring
	-- FontString can be reused after clearing the previous row's text.
	self.heightCache = nil
	self.heightGeometryCache = nil
	local measureText = self.measureText
	if measureText then measureText:SetText("") end
	for _, host in pairs(hosts) do
		CancelContentWidthUpdate(host)
		host.contentWidths = nil
	end
end

function TableView:EntryHeight(view, record, groupId)
	local root = BetterFriendsFrame
	local box = root and (view == "friends" and root.ScrollFrame and root.ScrollFrame.ScrollBox or view == "recent_allies" and root.RecentAlliesFrame and root.RecentAlliesFrame.ScrollBox)
	local host = box and hosts[box]
	local available = math.max(1, (box and box:GetWidth() or 600) - (host and host.actionGutter or ACTION_GUTTER))
	return self:GetRowHeight(view, record, available, host and (host.resizing or host.contentWidths) and host.geometry or nil, nil, groupId)
end

function TableView:Geometry(view, available, resizingID, resizingWidth, layout, contentWidths)
	layout = layout or self:GetReadLayout(view)
	local columns, total = {}, 0
	for _, column in ipairs(layout.columns) do
		if column.visible then
			local definition = fields[column.id] or { width = 130, min = 60 }
			local fittedWidth = column.autoWidth and contentWidths and contentWidths[column.id]
			local fixedWidth = (column.id == resizingID and resizingWidth) or fittedWidth or column.width
			columns[#columns + 1] = { column = column, width = fixedWidth or definition.width, min = definition.min, auto = not fixedWidth, expand = definition.expand ~= false }
			total = total + columns[#columns].width
		end
	end
	local delta, capacity = available - total, 0
	for _, entry in ipairs(columns) do
		entry.auto = entry.auto and (delta < 0 or entry.expand)
		if entry.auto then capacity = capacity + (delta >= 0 and 1 or entry.width - entry.min) end
	end
	for _, entry in ipairs(columns) do
		if entry.auto and capacity > 0 then
			entry.width = entry.width + (delta >= 0 and delta / capacity or math.max(delta, -capacity) * (entry.width - entry.min) / capacity)
		end
	end
	total = 0
	for _, entry in ipairs(columns) do entry.x = total; total = total + entry.width end
	return columns, total
end

function TableView:Refresh(view, refreshMode)
	local geometryOnly = refreshMode == "layout"
	if view == "friends" then
		local friends = BFL:GetModule("FriendsList")
		if friends and not geometryOnly then
			friends.lastBuildSignature = nil
			if refreshMode ~= "sort" then friends.forceLayoutRebuild = true end
			if friends.RenderDisplay then friends:RenderDisplay() end
		end
		local review = BFL:GetModule("LegacySettingsReview")
		if review and review.QueueSample then review:QueueSample() end
	elseif not geometryOnly then
		local recent = BFL:GetModule("RecentAllies")
		local frame = BetterFriendsFrame and BetterFriendsFrame.RecentAlliesFrame
		if recent and frame and frame:IsShown() then recent:Refresh(frame, ScrollBoxConstants.RetainScrollPosition) end
	end
	for _, host in pairs(hosts) do if host.view == view then self:LayoutHost(host) end end
	if view == "friends" and geometryOnly then
		local friends = BFL:GetModule("FriendsList")
		if friends and friends.RefreshVisibleSelfRow then friends:RefreshVisibleSelfRow() end
	end
	local ui = BFL:GetModule("FriendsUI")
	if not geometryOnly and ui and ui.RefreshSortButtonText then ui:RefreshSortButtonText() end
end

function TableView:OpenSettings(view, columnID)
	if not self:IsActive() or not self:HasView(view) then return end
	if self.editorView ~= view then self.editorID = nil end
	self.editorView = view
	if columnID and self:CanStyleColumn(self:FindReadColumn(view, columnID)) then
		self.editorID, self.editorFocus = columnID, "table.font"
	end
	local settings = BFL:GetModule("Settings")
	if settings then settings:ShowLegacyReview("table") end
	local editor = BFL:GetModule("TableSettings")
	if editor then editor:RequestRefresh(view) end
end

function TableView:OnStyleChanged()
	for _, host in pairs(hosts) do
		if not self:IsActive() then
			if host.extentTimer then host.extentTimer:Cancel(); host.extentTimer = nil end
			host.header:Hide()
			host.slider:Hide()
			host.offset = 0
			if host.view == "friends" then host.scrollBox:ClearAllPoints(); host.scrollBox:SetAllPoints(host.parent) end
		end
	end
end

function TableView:Initialize()
	-- Module initialization order is unspecified; preserve any editor opened earlier.
	self.editorView = self.editorView or "friends"
	self.drafts = self.drafts or {}
end

function TableView:EditorColumn()
	local layout, _, indices = self:GetReadLayout(self.editorView)
	local column = layout.columns[indices[self.editorID] or 1]
	self.editorID = column.id
	return column
end

function TableView:Draft()
	self:SyncDraftSource()
	local view, column = self.editorView or "friends", self:EditorColumn()
	local key = view .. ":" .. column.id
	if not self.drafts[key] then self.drafts[key] = CopyTable(column) end
	self.drafts[key].visible, self.drafts[key].width = column.visible, column.width
	return self.drafts[key]
end

function TableView:ApplyDraft()
	local view, draft = self.editorView, self:Draft()
	if draft.format ~= nil and (not self:ValidateFormat(view, draft.format) or not draft.title or draft.title:match("^%s*$")) then return false end
	local layout, mode = self:GetLayout(view)
	for index, column in ipairs(layout.columns) do
		if column.id == draft.id then
			local copy = CopyTable(draft)
			copy.visible, copy.width = column.visible, column.width
			layout.columns[index] = copy
			-- Alignment changes only need to relayout the existing cells.
			if column.wrap == draft.wrap and column.format == draft.format
				and column.title == draft.title and column.sortField == draft.sortField
				and column.font == draft.font and column.fontSize == draft.fontSize
				and column.fontFlags == draft.fontFlags then mode = "layout" end
			break
		end
	end
	self:SaveLayout(view, layout, mode)
	return true
end

function TableView:CreateColumn(duplicate)
	local view, layout = self.editorView, self:GetLayout(self.editorView)
	if #layout.columns >= 64 then return end
	local source = duplicate and self:EditorColumn()
	local column = { id = "custom:" .. layout.nextID, title = source and self:Title(source) or BFL.L.TABLE_NEW_COLUMN,
		format = source and (source.format or ("%" .. source.id .. "%")) or "%name%", sortField = source and (source.sortField or source.id) or "text", visible = true, wrap = source and source.wrap == true or false,
		alignment = source and self:GetAlignment(source) or nil, hideHeader = source and source.hideHeader }
	if source then
		column.autoWidth = source.autoWidth
		CopyColumnFont(column, source)
	end
	layout.nextID = layout.nextID + 1
	layout.columns[#layout.columns + 1] = column
	self.editorID = column.id
	self:SaveLayout(view, layout)
end

function TableView:ConfirmReset(view, id)
	StaticPopupDialogs.BFL_TABLE_RESET = StaticPopupDialogs.BFL_TABLE_RESET or {
		text = BFL.L.TABLE_RESET_CONFIRM, button1 = YES, button2 = NO, timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		OnAccept = function(_, data)
			local layout = TableView:GetLayout(data.view)
			if data.id then
				for index, column in ipairs(layout.columns) do if column.id == data.id then table.remove(layout.columns, index); break end end
			else layout = TableView:DefaultLayout(data.view) end
			TableView:SaveLayout(data.view, layout)
			for key in pairs(TableView.drafts) do
				if (data.id and key == data.view .. ":" .. data.id) or (not data.id and key:sub(1, #data.view + 1) == data.view .. ":") then
					TableView.drafts[key] = nil
				end
			end
		end,
	}
	StaticPopupDialogs.BFL_TABLE_RESET.text = id and BFL.L.TABLE_DELETE_CONFIRM or BFL.L.TABLE_RESET_CONFIRM
	StaticPopup_Show("BFL_TABLE_RESET", nil, nil, { view = view, id = id })
end

function TableView:PreviewRecords(view)
	local L = BFL.L
	local online = L.SETTINGS_LEGACY_SAMPLE_ONLINE or "Aster"
	local longName = L.SETTINGS_LEGACY_SAMPLE_LONG or "Evergreen"
	local offline = L.SETTINGS_LEGACY_SAMPLE_OFFLINE or "Clover"
	local zone = L.SETTINGS_LEGACY_SAMPLE_ZONE or "Dornogal"
	local realm = BFL.IsForever and "PVE" or L.SETTINGS_LEGACY_SAMPLE_REALM or "Moonhaven"
	local now = GetServerTime and GetServerTime() or 10000
	if view == "recent_allies" then
		return {
			{ _isMock = true, characterData = { name = longName, fullName = longName .. "-" .. realm, realmName = realm, classID = 8, level = 39 },
				stateData = { isOnline = true, currentLocation = zone, pinExpirationDate = now + 86400 },
				interactionData = { note = L.TABLE_PREVIEW_NOTE or L.TABLE_PREVIEW, interactions = {{ description = DUNGEONS or L.TABLE_INTERACTION, timestamp = now - 300 }} } },
			{ _isMock = true, characterData = { name = offline, fullName = offline .. "-" .. realm, realmName = realm, classID = 11, level = 36 },
				stateData = { isOnline = false, friendRequestSentThisSession = true },
				interactionData = { interactions = {{ description = QUESTS_LABEL or L.TABLE_INTERACTION, timestamp = now - 3600 }} } },
		}
	end
	local mage = C_CreatureInfo and C_CreatureInfo.GetClassInfo and C_CreatureInfo.GetClassInfo(8)
	local main = { clientProgram = "WoW", wowProjectID = WOW_PROJECT_ID, isOnline = true, gameAccountID = 1,
		characterName = longName, realmName = realm, areaName = zone, richPresence = zone }
	local alt = { clientProgram = "WoW", wowProjectID = WOW_PROJECT_ID, isOnline = true, gameAccountID = 2,
		characterName = offline, realmName = realm, areaName = zone, richPresence = WORLD_OF_WARCRAFT or "WoW" }
	local tags = BFL:GetModule("FriendTags")
	local examples = tags and tags:CreateSettingsTagExamples()
	return {
		{ uid = "bnet_TablePreview", type = "bnet", _isMock = true, connected = true, isFavorite = true,
			name = online, accountName = online, battleTag = online .. "#1234", characterName = longName, level = 39,
			className = mage and mage.className, classFile = "MAGE", classID = 8, factionName = "Alliance",
			areaName = zone, realmName = realm, note = L.TABLE_PREVIEW_NOTE or L.TABLE_PREVIEW, gameAccountInfo = main, gameAccounts = { main, alt }, numGameAccounts = 2,
			_previewTitleIcon = "Interface\\ChatFrame\\UI-ChatIcon-WoW", settingsTagDefinitions = examples and { examples[1], examples[2], examples[3] } },
		{ uid = "bnet_TablePreviewOffline", type = "bnet", _isMock = true, connected = false,
			name = offline, accountName = offline, battleTag = offline .. "#1234", lastOnlineTime = now - 86400 },
	}
end

local function LayoutPassiveHeaders(clip, headers, geometry, offset)
	local ui = BFL:GetModule("FriendsUI")
	for index, entry in ipairs(geometry) do
		local header = headers[index]
		if not header then
			header = CreateFrame("Button", nil, clip, "BFLWhoColumnHeaderTemplate")
			header:EnableMouse(false)
			headers[index] = header
		end
		ui:StyleModernWhoHeader(header)
		header:ClearAllPoints()
		header:SetPoint("TOPLEFT", entry.x - offset, 0)
		header:SetWidth(entry.width)
		header:SetText(entry.column.hideHeader and "" or HeaderTitle(entry.column))
		header:Show()
	end
	for index = #geometry + 1, #headers do headers[index]:Hide() end
end

function TableView:RenderPreview(parent)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetPoint("TOPLEFT"); frame:SetPoint("TOPRIGHT"); frame:SetHeight(100)
	local view = self.editorView or "friends"
	local host = { view = view, geometry = {}, offset = 0, rows = {}, actionGutter = ACTION_GUTTER }
	local draft = self:Draft()
	local clip = CreateFrame("Frame", nil, frame)
	clip:SetPoint("TOPLEFT", 0, -23); clip:SetPoint("TOPRIGHT", -ACTION_GUTTER, -23); clip:SetHeight(24); clip:SetClipsChildren(true)
	local ui = BFL:GetModule("FriendsUI")
	local rows = {}
	for _, sample in ipairs(self:PreviewRecords(view)) do
		local row = CreateFrame("Button", nil, frame, "BFLModernSocialCardSurfaceTemplate")
		row:SetPoint("TOPLEFT", 0, -49); row:SetPoint("TOPRIGHT", 0, -49)
		row:EnableMouse(false)
		row.tablePreview, row.tableRecord = true, sample
		row.tableConnected = view == "friends" and sample.connected or view == "recent_allies" and sample.stateData.isOnline
		row.friendData = view == "friends" and sample or { type = "wow", connected = row.tableConnected }
		if ui and ui.StyleFriendCard then ui:StyleFriendCard(row) end
		local context, _, visual = self:Context(view, sample)
		self:InitializeRow(row, host, context, visual)
		rows[#rows + 1] = row
	end
	local headers = {}
	local caption = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	caption:SetPoint("TOPLEFT")
	local layingOut
	local function LayoutPreview()
		if layingOut then return end
		layingOut = true
		caption:SetText(BFL.L.TABLE_PREVIEW .. (not draft.visible and (" - " .. BFL.L.FRIEND_TAGS_COMPACT_HIDDEN) or ""))
		local available = math.max(120, frame:GetWidth() - ACTION_GUTTER)
		local layout = self:GetLayout(view)
		for index, column in ipairs(layout.columns) do
			if column.id == draft.id then layout.columns[index] = draft; break end
		end
		local fittedWidth
		if draft.autoWidth then
			local renderer = BFL:GetModule("FriendsList")
			local measurement = { { column = draft, width = MAX_COLUMN_WIDTH } }
			ResolveGeometryFonts(measurement, renderer)
			local favorite = self:FindReadColumn(view, "favorite")
			fittedWidth = self:MeasureHeaderWidth(draft)
			for _, row in ipairs(rows) do
				fittedWidth = math.max(fittedWidth, self:MeasureCellWidth(measurement[1], row.tableContext,
					row.tableVisual, renderer, favorite and favorite.visible, row.tableConnected))
			end
			fittedWidth = math.min(MAX_COLUMN_WIDTH, math.ceil(fittedWidth))
		end
		local geometry, total = self:Geometry(view, available, nil, nil, layout, fittedWidth and { [draft.id] = fittedWidth })
		local selected
		for _, entry in ipairs(geometry) do
			if entry.column.id == draft.id then entry.column = draft; selected = entry end
		end
		if not selected then
			selected = { column = draft, x = total, width = fittedWidth or draft.width or 130 }
			geometry[#geometry + 1] = selected
		end
		local offset = math.max(0, selected.x + selected.width - available)
		if draft.id ~= "name" and self:CanStyleColumn(draft) and offset > 0 then
			local name = self:FindReadColumn(view, "name")
			local nameWidth = math.min(150, math.floor(available * 0.4))
			geometry = {
				{ column = name, x = 0, width = nameWidth },
				{ column = draft, x = nameWidth, width = math.min(selected.width, available - nameWidth) },
			}
			offset = 0
		end
		host.geometry, host.offset = geometry, offset
		LayoutPassiveHeaders(clip, headers, geometry, host.offset)
		local top = 49
		for _, row in ipairs(rows) do
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -top); row:SetPoint("TOPRIGHT", 0, -top)
			self:LayoutRow(row, host)
			top = top + row:GetHeight()
		end
		local height = math.max(100, top + 9)
		if frame:GetHeight() ~= height then frame:SetHeight(height) end
		if parent:GetHeight() ~= height then parent:SetHeight(height) end
		layingOut = nil
	end
	frame:SetScript("OnSizeChanged", LayoutPreview)
	LayoutPreview()
	return {
		Update = function(_, restyle)
			draft = self:Draft()
			if restyle and ui and ui.StyleFriendCard then
				for _, row in ipairs(rows) do ui:StyleFriendCard(row) end
			end
			LayoutPreview()
		end,
		Show = function(preview)
			frame:SetParent(parent)
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT"); frame:SetPoint("TOPRIGHT")
			frame:SetScript("OnSizeChanged", LayoutPreview)
			frame:Show()
			preview:Update(true)
		end,
		Release = function()
			frame:SetScript("OnSizeChanged", nil)
			frame:Hide()
			frame:SetParent(nil)
		end,
	}
end

-- UI methods follow the model so the model can also be exercised without frames.

local function Tip(owner, title, body)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(title or "")
	if body and body ~= "" then GameTooltip:AddLine(body, 1, 1, 1, true) end
	GameTooltip:Show()
end

local function GetViewEditBox(dialog)
	return dialog.EditBox or dialog.editBox or dialog:GetEditBox()
end

local function ConfirmNamedViewAction(view, name, remove)
	local which = remove and "BFL_TABLE_DELETE_VIEW" or "BFL_TABLE_LOAD_VIEW"
	StaticPopupDialogs[which] = {
		text = remove and BFL.L.TABLE_DELETE_VIEW_CONFIRM or BFL.L.TABLE_LOAD_VIEW_CONFIRM,
		button1 = YES, button2 = NO, timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		OnAccept = function(_, data)
			if remove then TableView:DeleteNamedView(data.view, data.name)
			else TableView:LoadNamedView(data.view, data.name) end
		end,
	}
	StaticPopup_Show(which, name, nil, { view = view, name = name })
end

function TableView:PromptNameView(view, previous)
	local which = "BFL_TABLE_NAME_VIEW"
	local function UpdateAccept(editBox)
		local dialog = editBox:GetParent()
		local data = dialog.data
		local name = NormalizeViewName(editBox:GetText())
		local button = dialog.button1 or dialog:GetButton1()
		button:SetEnabled(name ~= nil and data ~= nil
			and (name == data.previous or not Read(GetNamedViews(data.view), name, "table")))
	end
	StaticPopupDialogs[which] = {
		text = BFL.L.TABLE_VIEW_NAME, button1 = SAVE or ACCEPT, button2 = CANCEL, hasEditBox = true,
		timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		OnShow = function(dialog, data)
			local box = GetViewEditBox(dialog)
			box:SetMaxLetters(48)
			box:SetText(data.previous or "")
			box:HighlightText()
			box:SetFocus()
			UpdateAccept(box)
		end,
		OnAccept = function(dialog, data)
			TableView:SaveNamedView(data.view, GetViewEditBox(dialog):GetText(), data.previous)
		end,
		EditBoxOnTextChanged = UpdateAccept,
		EditBoxOnEnterPressed = function(box)
			local dialog = box:GetParent()
			local button = dialog.button1 or dialog:GetButton1()
			if button:IsEnabled() then button:Click() end
		end,
	}
	BFL.ShowInputDialog(which, nil, nil, { view = view, previous = previous })
end

function TableView:PopulateSavedViewsMenu(root, view)
	root:CreateButton(BFL.L.TABLE_SAVE_VIEW, function() self:PromptNameView(view) end)
	local names, saved = {}, GetNamedViews(view)
	for key, layout in pairs(saved or {}) do
		if NormalizeViewName(key) == key and Safe(layout, "table") then names[#names + 1] = key end
	end
	table.sort(names)
	if #names > 0 then root:CreateDivider() end
	for _, name in ipairs(names) do
		local entry = root:CreateButton(name)
		entry:CreateButton(APPLY, function() ConfirmNamedViewAction(view, name) end)
		entry:CreateButton(EDIT, function() self:PromptNameView(view, name) end)
		entry:CreateButton(DELETE, function() ConfirmNamedViewAction(view, name, true) end)
	end
end

function TableView:ConfirmWidthReset(view)
	StaticPopupDialogs.BFL_TABLE_RESET_WIDTHS = StaticPopupDialogs.BFL_TABLE_RESET_WIDTHS or {
		text = BFL.L.TABLE_CONFIRM_WIDTHS,
		button1 = YES,
		button2 = NO,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		OnAccept = function(_, data)
			TableView:ResetColumnWidths(data.view)
		end,
	}
	StaticPopup_Show("BFL_TABLE_RESET_WIDTHS", nil, nil, { view = view })
end

function TableView:HeaderMenu(owner, view, gamepadWidth)
	local gamepad = gamepadWidth and BFL:GetModule("ForeverGamepad")
	local anchor = (gamepad and gamepad:GetContextMenuOwner(owner)) or owner
	BFL.CreateContextMenu(anchor, function(_, root)
		if owner.column then root:CreateTitle(BFL.L.TABLE_SCOPE_COLUMN) end
		if gamepadWidth and owner.column then
			local id = owner.column.id
			local function MoveColumn(direction)
				local layout, _, indices = self:GetReadLayout(view)
				local index = indices[id]
				if not index then return end
				local columns = layout.columns
				for target = index + direction, direction < 0 and 1 or #columns, direction do
					if columns[target].visible then
						self:MoveColumn(view, id, columns[target].id, direction > 0)
						return
					end
				end
			end
			local function ResizeColumn(delta)
				local column = self:FindReadColumn(view, id)
				if column then self:SetColumnWidth(view, id, (column.width or gamepadWidth) + delta) end
			end
			root:CreateButton(SORT or BFL.L.RAID_TOOLS_SORT_HEADER, function()
				self:ToggleSort(view, id)
			end)
			root:CreateButton(BFL.L.FOREVER_GAMEPAD_MOVE_COLUMN_LEFT, function() MoveColumn(-1) end)
			root:CreateButton(BFL.L.FOREVER_GAMEPAD_MOVE_COLUMN_RIGHT, function() MoveColumn(1) end)
			root:CreateButton(BFL.L.FOREVER_GAMEPAD_NARROW_COLUMN, function() ResizeColumn(-16) end)
			root:CreateButton(BFL.L.FOREVER_GAMEPAD_WIDEN_COLUMN, function() ResizeColumn(16) end)
			root:CreateDivider()
		end
		if owner.column then
			local id = owner.column.id
			local host = headerHosts[owner]
			if host then
				root:CreateButton(BFL.L.TABLE_FIT_WIDTH, function()
					local current = self:FindReadColumn(view, id)
					if current and current.visible then self:FitColumnWidth(host, current) end
				end)
			end
			root:CreateCheckbox(BFL.L.TABLE_AUTO_WIDTH, function()
				local current = self:FindReadColumn(view, id)
				return current ~= nil and current.autoWidth == true
			end, function() self:ToggleAutoWidth(view, id) end)
			if self:CanStyleColumn(owner.column) then
				root:CreateButton(BFL.L.TABLE_COLUMN_FONT, function() self:OpenSettings(view, id) end)
			end
			root:CreateCheckbox(BFL.L.TABLE_SHOW_COLUMN_HEADER, function()
				local current = self:FindReadColumn(view, id)
				return current ~= nil and not current.hideHeader
			end, function()
				local current = self:FindReadColumn(view, id)
				if current then self:SetHeaderVisible(view, id, current.hideHeader == true) end
			end)
		end
		if owner.column and self:CanWrap(owner.column) then
			local id = owner.column.id
			local label = id == "tags" and BFL.L.TABLE_TAG_LAYOUT_WRAP or BFL.L.TABLE_TEXT_WRAP
			root:CreateCheckbox(label, function()
				local current = self:FindReadColumn(view, id)
				return current ~= nil and current.wrap == true
			end, function()
				local current = self:FindReadColumn(view, id)
				if current then self:SetWrap(view, id, not current.wrap) end
			end)
		end
		if owner.column then root:CreateDivider() end
		root:CreateTitle(BFL.L.TABLE_SCOPE_VIEW)
		root:CreateButton(BFL.L.TABLE_COLUMNS, function() self:OpenSettings(view) end)
		self:PopulateSavedViewsMenu(root:CreateButton(BFL.L.TABLE_SAVED_VIEWS), view)
		root:CreateButton(BFL.L.TABLE_RESET_SORT, function() self:ResetSort(view) end)
		root:CreateButton(BFL.L.TABLE_RESET_WIDTHS, function() self:ConfirmWidthReset(view) end)
		root:CreateDivider()
		for _, column in ipairs(self:GetReadLayout(view).columns) do
			local id = column.id
			root:CreateCheckbox(self:Title(column), function()
				local current = self:FindReadColumn(view, id)
				return current ~= nil and current.visible
			end, function()
				local current = self:FindReadColumn(view, id)
				if current then self:SetVisible(view, id, not current.visible) end
			end)
		end
	end)
end

function TableView:OpenGamepadHeaderMenu(button)
	local host = headerHosts[button]
	if not host or not button.column then return end
	for _, entry in ipairs(host.geometry) do
		if entry.column.id == button.column.id then
			self:HeaderMenu(button, host.view, entry.width)
			return
		end
	end
end

-- Keep the native MinimalScrollBar controls and mouse behavior; orient its
-- existing artwork horizontally instead of introducing a separate slider skin.
function TableView:InitializeHorizontalScrollBar(bar)
	bar:SetHorizontal(true)
	bar.thumbAnchor = "LEFT"
	bar:SetHeight(17)
	bar.Back:ClearAllPoints(); bar.Back:SetPoint("LEFT"); bar.Back:SetSize(11, 17)
	bar.Forward:ClearAllPoints(); bar.Forward:SetPoint("RIGHT"); bar.Forward:SetSize(11, 17)
	local track, thumb = bar.Track, bar.Track.Thumb
	track:ClearAllPoints(); track:SetPoint("LEFT", 19, 0); track:SetPoint("RIGHT", -19, 0); track:SetHeight(8)
	thumb.isHorizontal = true
	thumb:SetHeight(8)
	local function RotateAtlas(texture, atlas, thumbLength)
		local info = BFL.GetAtlasInfo(atlas)
		local file = info and (info.file or info.filename)
		if not file then return end
		-- Use backing-file coordinates to rotate the atlas region.
		local left, right, top, bottom = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
		if thumbLength then
			bottom = top + (bottom - top) * math.min(thumbLength / info.height, 1)
		else
			texture:SetSize(info.height, info.width)
		end
		texture:SetTexture(file)
		texture:SetTexCoord(right, top, left, top, right, bottom, left, bottom)
	end
	local function RotateArrow(button)
		RotateAtlas(button.Texture, button:GetAtlas())
	end
	local function AnchorSlices(owner)
		owner.Begin:ClearAllPoints()
		owner.Begin:SetPoint("LEFT", owner, "LEFT")
		owner.End:ClearAllPoints()
		owner.End:SetPoint("RIGHT", owner, "RIGHT")
		owner.Middle:ClearAllPoints()
		owner.Middle:SetPoint("TOPLEFT", owner.Begin, "TOPRIGHT")
		owner.Middle:SetPoint("BOTTOMRIGHT", owner.End, "BOTTOMLEFT")
	end
	for _, arrow in ipairs({ bar.Back, bar.Forward }) do
		arrow:SetDisplacedRegions(1, 1, arrow.Texture)
		hooksecurefunc(arrow, "OnButtonStateChanged", RotateArrow)
		RotateArrow(arrow)
	end
	local trackBegin, trackEnd, trackMiddle = track.Begin:GetAtlas(), track.End:GetAtlas(), track.Middle:GetAtlas()
	AnchorSlices(track)
	AnchorSlices(thumb)
	RotateAtlas(track.Begin, trackBegin)
	RotateAtlas(track.End, trackEnd)
	RotateAtlas(track.Middle, trackMiddle)
	local function RefreshThumb()
		local middle, begin, ending = thumb:GetAtlas()
		RotateAtlas(thumb.Begin, begin)
		RotateAtlas(thumb.End, ending)
		RotateAtlas(thumb.Middle, middle, thumb:GetWidth())
	end
	-- Blizzard's vertical sizing script reads the region's Atlas directly.
	-- The horizontal variant instead crops the same slice of the backing file.
	thumb:SetScript("OnSizeChanged", RefreshThumb)
	hooksecurefunc(thumb, "OnButtonStateChanged", RefreshThumb)
	RefreshThumb()
end

local function AnchorScrollBoxBottom(host, hasOverflow)
	host.scrollBox:SetPoint("BOTTOMRIGHT", host.viewport, "BOTTOMRIGHT", 0, hasOverflow and 20 or 0)
end

function TableView:SetRecentAlliesStateIconCount(scrollBox, count)
	local host = hosts[scrollBox]
	local gutter = RECENT_ALLIES_ACTION_GUTTERS[count] or ACTION_GUTTER
	if not host or host.actionGutter == gutter then return end
	host.actionGutter = gutter
	host.headerClip:SetPoint("BOTTOMRIGHT", -gutter, 0)
	host.gear:SetWidth(gutter - 4)
	self:LayoutHost(host)
end

function TableView:BeginWindowOpen()
	if self:IsActive() then self:BeginLayoutBatch(true) end
end

function TableView:BeginLayoutBatch(reopening)
	if self.layoutBatch then
		if not reopening then self.layoutBatch.reopening = nil end
		return
	end

	local batch = { layouts = {}, reopening = reopening }
	self.layoutBatch = batch
	-- Window and style changes can request layout before the final section is visible.
	C_Timer.After(0, function()
		self.layoutBatch = nil
		local shown = BetterFriendsFrame and BetterFriendsFrame:IsShown()
		if shown then
			for _, view in ipairs({ "friends", "recent_allies" }) do
				local layout = batch.layouts[view]
				if layout then
					self:Configure(layout.parent, view, layout.scrollBox, layout.scrollBar, batch.reopening and view == "friends")
				end
			end
		end

		local friends = batch.renderFriends and BFL:GetModule("FriendsList")
		if friends then friends:RenderDisplay(shown and batch.ignoreVisibility, shown and batch.reopening) end
	end)
end

function TableView:DeferOpeningRender(ignoreVisibility)
	local batch = self.layoutBatch
	if not batch then return false end
	batch.renderFriends = true
	batch.ignoreVisibility = batch.ignoreVisibility or ignoreVisibility
	return true
end

function TableView:RequestConfigure(parent, view, scrollBox, scrollBar, requireHost)
	local batch = self.layoutBatch
	-- Recent Allies needs a host before it installs the provider and sets its action gutter.
	if not batch or (requireHost and self:IsActive() and not hosts[scrollBox]) then
		return self:Configure(parent, view, scrollBox, scrollBar)
	end
	if parent and scrollBox then
		batch.layouts[view] = { parent = parent, scrollBox = scrollBox, scrollBar = scrollBar }
	end
end

function TableView:Configure(parent, view, scrollBox, scrollBar, reopening)
	if not parent or not scrollBox then return end
	local host = hosts[scrollBox]
	local active = self:IsActive()
	if not host and not active then return end
	if not host then
		host = { parent = parent, view = view, scrollBox = scrollBox, scrollBar = scrollBar, offset = 0, actionGutter = ACTION_GUTTER, headers = {}, rows = setmetatable({}, { __mode = "k" }) }
		hosts[scrollBox] = host
		host.header = CreateFrame("Frame", nil, parent)
		host.header.BFL_DarkManagedSubtree = true
		host.header:SetPoint("TOPLEFT", 0, 0)
		host.header:SetPoint("TOPRIGHT", -18, 0)
		host.header:SetHeight(24)
		host.header:SetClipsChildren(true)
		host.header:SetScript("OnHide", function()
			if host.finishInteraction then host.finishInteraction(false) end
			CancelContentWidthUpdate(host)
		end)
		host.gear = CreateFrame("Button", nil, host.header, "BFLWhoColumnHeaderTemplate")
		host.gear:SetSize(COLUMN_MENU_WIDTH, 24)
		host.gear:SetText("...")
		host.gear:SetNormalFontObject("BetterFriendlistFontHighlightSmall")
		host.gear:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
		host.gear:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
		local label = host.gear:GetFontString()
		if label then
			label:ClearAllPoints()
			label:SetPoint("CENTER", host.gear, "RIGHT", -COLUMN_MENU_WIDTH / 2, 0)
		end
		host.gear:SetScript("OnClick", function() self:HeaderMenu(host.gear, view) end)
		host.gear:SetScript("OnEnter", function(owner) Tip(owner, BFL.L.TABLE_COLUMNS) end)
		host.gear:SetScript("OnLeave", GameTooltip_Hide)
		host.headerClip = CreateFrame("Frame", nil, host.header)
		host.headerClip:SetPoint("TOPLEFT")
		host.headerClip:SetPoint("BOTTOMRIGHT", -host.actionGutter, 0)
		host.headerClip:SetClipsChildren(true)
		host.gear:SetPoint("TOPRIGHT", host.header, "TOPRIGHT")
		-- The roster clips its children. Parent the rotated artwork alongside
		-- the roster so clipping cannot flatten its rotated texture coordinates.
		local sliderParent = parent:DoesClipChildren() and parent:GetParent() or parent
		host.slider = CreateFrame("EventFrame", nil, sliderParent, "MinimalScrollBar")
		host.slider:Hide()
		host.header:HookScript("OnHide", function() host.slider:Hide() end)
		host.header:HookScript("OnShow", function()
			host.slider:SetShown(self:IsActive() and (host.maxOffset or 0) > 0)
			self:QueueContentWidthUpdate(host.scrollBox)
		end)
		self:InitializeHorizontalScrollBar(host.slider)
		local scrollbarStyle = BFL:GetModule("ScrollbarStyle")
		if scrollbarStyle then scrollbarStyle:Register(host.slider, sliderParent) end
		host.slider:RegisterCallback("OnScroll", function(_, percentage)
			host.offset = percentage * (host.maxOffset or 0)
			-- LayoutHost positions cells once after updating the scrollbar and headers.
			if not host.layingOut then self:PositionCells(host) end
		end, host)
		host.header:HookScript("OnSizeChanged", function()
			if not host.layingOut and not host.reopening then self:LayoutHost(host) end
		end)
	end
	if not active then
		host.header:Hide()
		host.slider:Hide()
		if view == "friends" then scrollBox:ClearAllPoints(); scrollBox:SetAllPoints(parent) end
		host.offset = 0
		return
	end
	host.reopening = reopening
	host.header:Show()
	local ui = BFL:GetModule("FriendsUI")
	ui:StyleModernWhoHeader(host.gear)
	-- The Friends list defines the Table grid, even while its tab is hidden.
	host.viewport = view == "recent_allies" and BetterFriendsFrame and BetterFriendsFrame.ScrollFrame or parent
	scrollBox:ClearAllPoints()
	scrollBox:SetPoint("TOPLEFT", host.viewport, "TOPLEFT", 0, -26)
	AnchorScrollBoxBottom(host, (host.maxOffset or 0) > 0)
	host.header:ClearAllPoints()
	host.header:SetPoint("BOTTOMLEFT", scrollBox, "TOPLEFT", 0, 2)
	host.header:SetPoint("BOTTOMRIGHT", scrollBox, "TOPRIGHT", 0, 2)
	host.slider:ClearAllPoints()
	host.slider:SetPoint("TOPLEFT", scrollBox, "BOTTOMLEFT", 0, -2)
	host.slider:SetPoint("TOPRIGHT", scrollBox, "BOTTOMRIGHT", 0, -2)
	if scrollBar then
		scrollBar:ClearAllPoints()
		scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", ui:GetModernScrollBarGap(), 0)
		scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", ui:GetModernScrollBarGap(), 0)
	end
	self:LayoutHost(host)
	host.reopening = nil
	return host
end

local function CursorX(frame)
	local x = GetCursorPosition()
	return x / frame:GetEffectiveScale()
end

-- The viewport stays visible even when scrolling clips the pressed header or grip.
local function TrackHeaderInteraction(host, owner, update, finish)
	host.interactionOwner = owner
	host.finishInteraction = function(commit)
		host.header:SetScript("OnUpdate", nil)
		host.interactionOwner, host.finishInteraction = nil, nil
		if commit then update(0) end
		finish(commit)
		TableView:QueueContentWidthUpdate(host.scrollBox)
	end
	host.header:SetScript("OnUpdate", function(_, elapsed)
		if IsMouseButtonDown("LeftButton") then
			update(elapsed)
		else
			host.finishInteraction(true)
		end
	end)
end

function TableView:CreateColumnGhost(column, width)
	local ghost = CreateFrame("Button", nil, UIParent, "BFLWhoColumnHeaderTemplate")
	ghost:EnableMouse(false)
	ghost:SetFrameStrata("TOOLTIP")
	BFL:GetModule("FriendsUI"):StyleModernWhoHeader(ghost)
	ghost:SetWidth(width); ghost:SetText(HeaderTitle(column)); ghost:SetAlpha(0.88)
	return ghost
end

function TableView:PositionColumnGhost(ghost)
	local x, y = GetCursorPosition()
	local scale = UIParent:GetEffectiveScale()
	ghost:ClearAllPoints(); ghost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
end

function TableView:CreateHeader(host, index)
	local button = CreateFrame("Button", nil, host.headerClip, "BFLWhoColumnHeaderTemplate")
	headerHosts[button] = host
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:SetScript("OnClick", function(_, mouse)
		if mouse == "RightButton" then
			self:HeaderMenu(button, host.view)
		elseif not button.dragged then
			self:ToggleSort(host.view, button.column.id)
		end
		button.dragged = nil
	end)
	button:SetScript("OnMouseDown", function(_, mouse)
		if mouse ~= "LeftButton" or host.finishInteraction then return end
		local start = CursorX(host.headerClip)
		local column, ghostWidth = button.column, button:GetWidth()
		local targetID, after
		button.dragged = nil
		if host.ghost then BFL:GetModule("FriendsUI"):StyleModernWhoHeader(host.ghost) end
		local function Update(elapsed)
			local clip = host.headerClip
			local x, y = GetCursorPosition()
			local scale = clip:GetEffectiveScale()
			x, y = x / scale, y / scale
			if math.abs(x - start) < 6 and not button.dragged then return end
			button.dragged = true
			if not host.ghost then
				host.ghost = self:CreateColumnGhost(column, ghostWidth)
				host.marker = host.headerClip:CreateTexture(nil, "OVERLAY")
				host.marker:SetSize(2, 24)
			end
			host.ghost:SetWidth(ghostWidth); host.ghost:SetText(HeaderTitle(column)); host.ghost:Show()
			self:PositionColumnGhost(host.ghost); button:SetAlpha(0.25)
			local _, centerY = clip:GetCenter()
			if not centerY or math.abs(y - centerY) > clip:GetHeight() / 2 then
				targetID = nil
				host.marker:Hide()
				return
			end
			local edge, clipWidth = x - clip:GetLeft(), clip:GetWidth()
			if host.maxOffset > 0 and elapsed > 0 then
				local pan = 420 * math.min(elapsed, 0.05)
				local offset = host.offset
				if edge < 20 then offset = math.max(0, offset - pan)
				elseif edge > clipWidth - 20 then offset = math.min(host.maxOffset, offset + pan) end
				if offset ~= host.offset then host.slider:SetScrollPercentage(offset / host.maxOffset, true) end
			end
			local relative = math.max(0, math.min(clipWidth, edge)) + host.offset
			local target = host.geometry[#host.geometry]
			after = true
			for _, entry in ipairs(host.geometry) do
				if relative < entry.x + entry.width / 2 then
					target, after = entry, false
					break
				end
			end
			targetID = target and target.column.id
			if not targetID then host.marker:Hide(); return end
			local boundary = target.x + (after and target.width or 0) - host.offset
			local markerX = math.max(0, math.min(clipWidth - 2, boundary - 1))
			local palette = BFL:GetModule("FriendsUI"):GetModernThemeColors()
			host.marker:SetColorTexture(palette.accent[1], palette.accent[2], palette.accent[3], 1)
			host.marker:ClearAllPoints(); host.marker:SetPoint("LEFT", clip, "LEFT", markerX, 0); host.marker:Show()
		end
		TrackHeaderInteraction(host, button, Update, function(commit)
			button:SetAlpha(1)
			if host.ghost then host.ghost:Hide(); host.marker:Hide() end
			if commit and button.dragged then self:MoveColumn(host.view, column.id, targetID, after) end
		end)
	end)
	button:SetScript("OnMouseUp", function(_, mouse)
		if mouse == "LeftButton" and host.interactionOwner == button then host.finishInteraction(true) end
	end)
	button:SetScript("OnEnter", function(owner) Tip(owner, self:Title(button.column), BFL.L.TABLE_HEADER_HELP) end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	local grip = CreateFrame("Button", nil, button)
	grip:RegisterForClicks("LeftButtonUp")
	grip.BFL_DarkInvisibleOverlayButton = true
	grip.BFL_SkipSkin = true
	button.resizeGrip = grip
	grip:SetPoint("TOPRIGHT"); grip:SetPoint("BOTTOMRIGHT"); grip:SetWidth(12)
	-- Keep the embossed grip inside the header without a separate hover surface.
	local dots = {}
	for row = -1, 1 do
		for column = 0, 1 do
			local shadow = grip:CreateTexture(nil, "ARTWORK")
			shadow:SetSize(2, 2); shadow:SetPoint("RIGHT", -8 + column * 3, row * 3 - 1)
			shadow:SetColorTexture(0, 0, 0, 0.75)
			local dot = grip:CreateTexture(nil, "OVERLAY")
			dot:SetSize(2, 2); dot:SetPoint("RIGHT", -9 + column * 3, row * 3)
			dots[#dots + 1] = dot
		end
	end
	function grip:RefreshVisual()
		local ui = BFL:GetModule("FriendsUI")
		local palette = ui:GetModernThemeColors()
		local active = self.pendingWidth ~= nil
		local emphasized = active or self.hovered
		local color = emphasized and palette.accent or palette.disabledText
		for _, dot in ipairs(dots) do dot:SetColorTexture(color[1], color[2], color[3], active and 1 or (emphasized and 0.9 or 0.45)) end
	end
	grip:SetScript("OnEnter", function(owner)
		owner.hovered = true; owner:RefreshVisual()
		Tip(owner, self:Title(button.column), BFL.L.TABLE_HEADER_HELP)
	end)
	grip:SetScript("OnLeave", function(owner) owner.hovered = nil; owner:RefreshVisual(); GameTooltip_Hide() end)
	grip:SetScript("OnMouseDown", function(_, mouse)
		if mouse ~= "LeftButton" or host.finishInteraction then return end
		local id = button.column.id
		local entry = host.geometry[index]
		if not entry then return end
		local original = entry.width
		local start = CursorX(grip)
		grip.pendingWidth = original
		grip:RefreshVisual()
		TrackHeaderInteraction(host, grip, function()
			local width = math.max(entry.min, math.min(MAX_COLUMN_WIDTH, math.floor(original + CursorX(grip) - start)))
			if math.abs(width - grip.pendingWidth) < 1 then return end
			grip.pendingWidth = width
			self:LayoutHost(host, id, width)
		end, function(commit)
			local width = grip.pendingWidth
			local wasResizing = host.resizing
			host.resizing = false
			grip.pendingWidth = nil
			grip:RefreshVisual()
			if commit and math.abs(width - original) >= 1 then
				self:SetColumnWidth(host.view, id, width)
			elseif wasResizing then
				self:LayoutHost(host)
			end
		end)
	end)
	grip:SetScript("OnMouseUp", function(_, mouse)
		if mouse == "LeftButton" and host.interactionOwner == grip then host.finishInteraction(true) end
	end)
	grip:SetScript("OnDoubleClick", function(_, mouse)
		if mouse ~= "LeftButton" then return end
		if host.interactionOwner == grip then host.finishInteraction(false) end
		self:FitColumnWidth(host, button.column)
	end)
	grip:SetScript("OnHide", function() grip.hovered = nil end)
	host.headers[index] = button
	return button
end

function TableView:LayoutHost(host, resizingID, resizingWidth)
	if host.layingOut or not host.header:IsShown() or not self:IsActive() then return end
	local available = math.max(1, host.scrollBox:GetWidth() - host.actionGutter)
	local layout, separateCharacter = self:GetReadLayout(host.view)
	local ui = BFL:GetModule("FriendsUI")
	if host.reopening and not resizingID and not host.resizing
		and host.laidOutLayout == layout and host.laidOutWidth == available
		and host.laidOutOffset == host.offset and host.laidOutTheme == (ui and ui.currentTheme) then
		return
	end
	host.layingOut = true
	local nameChanged = host.separateCharacter ~= nil and host.separateCharacter ~= separateCharacter
	host.separateCharacter = separateCharacter
	local measure = host.laidOutLayout ~= layout or host.fontVersion ~= (BFL:GetModule("FriendsList") or EMPTY_GEOMETRY).fontCacheVersion
	local geometry, total = self:Geometry(host.view, available, resizingID, resizingWidth, layout, host.contentWidths)
	local renderer = BFL:GetModule("FriendsList")
	ResolveGeometryFonts(geometry, renderer)
	host.fontVersion = renderer and renderer.fontCacheVersion
	local wrappedName, wrappedNameFormat, favoriteColumn = false, false, geometry.hasFavoriteColumn
	local showsLastOnline
	for _, entry in ipairs(geometry) do
		local id, format = entry.column.id, entry.column.format
		showsLastOnline = showsLastOnline or id == "lastonline" or (format and format:lower():find("%lastonline%", 1, true))
		if entry.column.wrap then
			wrappedName = wrappedName or id == "name"
			wrappedNameFormat = wrappedNameFormat or FormatUsesName(entry.column)
		end
	end
	-- Offsets do not change extents. Font metrics, column widths and the star inset do.
	local signature = geometry.fontSignature .. (wrappedName and favoriteColumn and ";favorite" or "")
	local changed = (host.wrapGeometrySignature and host.wrapGeometrySignature ~= signature)
		or (nameChanged and (wrappedName or wrappedNameFormat))
	host.geometry, host.resizing = geometry, resizingID ~= nil
	host.hasFavoriteColumn, host.showsLastOnline = favoriteColumn, showsLastOnline
	host.wrapGeometrySignature = signature
	host.slider:SetPanExtentPercentage(40 / math.max(1, total))
	host.slider:SetVisibleExtentPercentage(math.min(1, available / math.max(1, total)))
	-- Use the native thumb threshold so auto-fit rounding cannot show an empty track.
	local hasOverflow = host.slider:HasScrollableExtent()
	local hadOverflow = (host.maxOffset or 0) > 0
	host.maxOffset = hasOverflow and total - available or 0
	host.offset = math.min(host.offset, host.maxOffset)
	if hasOverflow ~= hadOverflow then AnchorScrollBoxBottom(host, hasOverflow) end
	host.slider:SetScrollPercentage(hasOverflow and host.offset / host.maxOffset or 0, true)
	host.slider:SetShown(hasOverflow and host.header:IsVisible())
	for index, entry in ipairs(geometry) do
		local button = host.headers[index] or self:CreateHeader(host, index)
		button.column = entry.column
		if ui then ui:StyleModernWhoHeader(button) end
		button.resizeGrip:RefreshVisual()
		button:SetWidth(entry.width)
		local title = entry.column.hideHeader and "" or HeaderTitle(entry.column)
		if layout.sort and layout.sort.id == entry.column.id then
			local direction = layout.sort.descending and "v" or "^"
			title = title == "" and direction or (title .. " " .. direction)
		end
		button:SetText(title)
		button:Show()
	end
	for index = #geometry + 1, #host.headers do host.headers[index]:Hide() end
	self:PositionCells(host, nameChanged)
	host.laidOutLayout, host.laidOutWidth = layout, available
	host.laidOutOffset, host.laidOutTheme = host.offset, ui and ui.currentTheme
	host.layingOut = nil
	if measure then self:QueueContentWidthUpdate(host.scrollBox) end
	if changed and not host.extentTimer then
		local timer = C_Timer.NewTimer(0, function()
			host.extentTimer = nil
			if not self:IsActive() then return end
			local view = host.scrollBox:GetView()
			if view then
				view:ClearElementExtentData()
				host.scrollBox:FullUpdate(ScrollBoxConstants.UpdateImmediately)
			end
		end)
		host.extentTimer = timer
	end
end

local function ClipButtonHitRect(button, left, width, available)
	local right = left + width
	local visible = left < available and right > 0
	if visible then
		button:SetHitRectInsets(math.max(0, -left), math.max(0, right - available), 0, 0)
	end
	button:SetShown(visible)
end

function TableView:RevealGamepadHeader(button)
	local host = headerHosts[button]
	if not host then return false end
	if not host.maxOffset or host.maxOffset <= 0 then return true end
	local available = math.max(1, host.scrollBox:GetWidth() - host.actionGutter)
	for index, entry in ipairs(host.geometry) do
		if host.headers[index] == button then
			local offset = host.offset
			if entry.x < offset or entry.width >= available then
				offset = entry.x
			elseif entry.x + entry.width > offset + available then
				offset = entry.x + entry.width - available
			end
			if offset ~= host.offset then
				host.slider:SetScrollPercentage(math.min(offset, host.maxOffset) / host.maxOffset, true)
			end
			return true
		end
	end
	return true
end

function TableView:GetVisibleGamepadHeader(scrollBox)
	local host = self:IsActive() and hosts[scrollBox]
	if not host then return end
	for index in ipairs(host.geometry or {}) do
		local button = host.headers[index]
		if button and button:IsVisible() then return button end
	end
end

function TableView:GetAdjacentGamepadHeader(button, step)
	local host = self:IsActive() and headerHosts[button]
	if not host then return end
	for index in ipairs(host.geometry or {}) do
		if host.headers[index] == button then
			local adjacent = index + step
			local target = host.geometry[adjacent] and host.headers[adjacent]
			if target then
				self:RevealGamepadHeader(target)
				if target:IsVisible() then return target end
			end
			return
		end
	end
end

function TableView:RestoreGamepadHeader(button, columnID)
	local host = self:IsActive() and headerHosts[button]
	if not host then return end
	for index, entry in ipairs(host.geometry or {}) do
		if entry.column.id == columnID then
			local target = host.headers[index]
			if target then
				self:RevealGamepadHeader(target)
				if target:IsVisible() then return target end
			end
			return
		end
	end
end

function TableView:PositionCells(host, updateNames)
	local available = math.max(1, host.scrollBox:GetWidth() - host.actionGutter)
	for index, entry in ipairs(host.geometry or {}) do
		local header = host.headers[index]
		if header then
			local left = entry.x - host.offset
			header:ClearAllPoints(); header:SetPoint("TOPLEFT", host.headerClip, "TOPLEFT", left, 0)
			ClipButtonHitRect(header, left, entry.width, available)
			local label = header:GetFontString()
			if label then
				label:ClearAllPoints(); label:SetPoint("CENTER", -3, 0); label:SetWidth(math.max(1, entry.width - 22))
			end
			if header.resizeGrip then
				local width = header.resizeGrip:GetWidth()
				ClipButtonHitRect(header.resizeGrip, left + entry.width - width, width, available)
			end
		end
	end
	local friends = updateNames and BFL:GetModule("FriendsList")
	for row in pairs(host.rows) do
		if row:IsShown() and row.tableContext and row.tableVisual then
			if friends and Safe(row.tableRecord, "table") then
				row.tableContext.name = Text(FriendNameText(friends, row.tableRecord, host.separateCharacter))
			end
			self:LayoutRow(row, host)
		end
	end
	host.laidOutOffset = host.offset
end

local function CellColor(db, key, fallback)
	local color = db and db:Get(key)
	if type(color) == "table" and color.r and color.g and color.b then
		return { color.r, color.g, color.b, color.a or 1 }
	end
	return fallback
end

local function GetFavoriteTextAnchor(text, value, wrap, alignment)
	local available = text:GetWidth()
	if wrap then
		-- Blizzard's selection API returns one rectangle per rendered line,
		-- in coordinates relative to the FontString's bottom-left corner.
		local areas = Safe(text:CalculateScreenAreaFromCharacterSpan(1, #value + 1), "table")
		local last = areas and areas[#areas]
		local left, width = Read(last, "left", "number"), Read(last, "width", "number")
		local bottom, height = Read(last, "bottom", "number"), Read(last, "height", "number")
		if left and width and bottom and height then
			return "BOTTOMLEFT", math.min(available, left + width) + FAVORITE_ICON_GAP, bottom + height / 2
		end
	end
	local measured = Safe(text:GetWrappedWidth(), "number")
	local textWidth = math.min(available, measured and measured > 0 and measured or available)
	local offset = AlignmentOffset(available, textWidth, alignment) + textWidth + FAVORITE_ICON_GAP
	if wrap then
		return "BOTTOMLEFT", offset, (Safe(text:GetLineHeight(), "number") or FAVORITE_ICON_SIZE) / 2
	end
	return "LEFT", offset, 0
end

local function LayoutFavorite(cell, friends, db, nameText, value, wrap, alignment, width)
	local icon = cell.favoriteIcon
	if not icon then
		icon = cell:CreateTexture(nil, "OVERLAY")
		icon:SetSize(FAVORITE_ICON_SIZE, FAVORITE_ICON_SIZE)
		cell.favoriteIcon = icon
	end
	local style = db and db:Get("favoriteIconStyle", "bfl")
	if icon.bflFavoriteStyle ~= style or not icon.bflFavoriteReady then
		local atlas = friends and friends.GetFavoriteIconAtlas and friends:GetFavoriteIconAtlas(style)
		if not (atlas and BFL.SetTextureOrAtlas and BFL.SetTextureOrAtlas(icon, atlas, FAVORITE_ICON)) then
			icon:SetTexture(FAVORITE_ICON)
		end
		icon.bflFavoriteStyle, icon.bflFavoriteReady = style, true
	end
	if nameText then
		local anchor, x, y = GetFavoriteTextAnchor(nameText, value, wrap, alignment)
		icon:ClearAllPoints()
		icon:SetPoint("LEFT", nameText, anchor, x, y)
		icon.tableIconX = nil
	else
		PositionCellIcon(icon, width, FAVORITE_ICON_SIZE, alignment)
	end
	icon:Show()
end

local function ShowGameAccountBadge(cell, icon, count, accent)
	if not count or count < 2 then return end
	cell.accountBadges = cell.accountBadges or {}
	local badge = cell.accountBadges[icon]
	if not badge then
		badge = cell:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
		badge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 3, 0)
		cell.accountBadges[icon] = badge
	end
	badge:SetTextColor(accent[1], accent[2], accent[3], 1)
	badge:SetText(tostring(count))
	badge:Show()
end

local function GetPickerAccounts(row)
	local record = Safe(row.tableRecord, "table")
	local accounts = row.tableVisual and row.tableVisual.accounts
	if row.tablePreview or not record or not accounts or #accounts < 2 or BFL:IsSecret(record.uid) then return nil end
	if Read(record, "uid") or Read(record, "battleTag") then return accounts end
end

local function GetAccountPicker(cell, row, friends)
	if row.bflSelfRow then return end
	if not (friends and friends.ShowGameAccountPicker and GetPickerAccounts(row)) then return nil end
	local picker = cell.accountPicker
	if not picker then
		picker = CreateFrame("Button", nil, cell)
		picker.BFL_DarkInvisibleOverlayButton = true
		picker.BFL_SkipSkin = true
		picker:RegisterForClicks("LeftButtonUp")
		picker:SetScript("OnClick", function(owner)
			local accounts = GetPickerAccounts(row)
			if accounts then friends:ShowGameAccountPicker(owner, row.tableRecord, accounts) end
		end)
		picker:SetScript("OnEnter", function(owner)
			local tooltip = BFL_Tooltip or GameTooltip
			tooltip:SetOwner(owner, "ANCHOR_RIGHT")
			tooltip:SetText(BFL.L.MENU_SWITCH_GAME_ACCOUNT)
			local details = row.tableContext.accountdetails
			if details and details ~= "" then tooltip:AddLine(details, 1, 1, 1, true) end
			tooltip:Show()
		end)
		picker:SetScript("OnLeave", function() (BFL_Tooltip or GameTooltip):Hide() end)
		cell.accountPicker = picker
	end
	-- The row's native link and right-click layers cover its cells.
	picker:SetFrameLevel(row:GetFrameLevel() + 10)
	return picker
end

local function LayoutAccountControls(cell, row, friends, db, palette, width, left, available, alignment)
	local visual = row.tableVisual or {}
	local record = row.tableRecord
	if row.tableConnected == false then cell.text:Hide(); return end
	if width < GAME_ICON_SIZE or not (friends and friends.SetFriendGameIcon and record)
		or (db and not db:Get("showGameIcon", true)) then return end
	friends:SetFriendGameIcon(cell.icon, record, GAME_ICON_SIZE)
	if not cell.icon:IsShown() then return end
	cell.text:Hide()

	local primary = Read(Read(record, "gameAccountInfo", "table"), "clientProgram")
	local counts = db and db:Get("showMultiAccountBadge", true) and visual.gameCounts
	local accent = palette and palette.accent or { 1, 0.82, 0 }
	if counts and primary then ShowGameAccountBadge(cell, cell.icon, counts[primary], accent) end

	local additional = 0
	local capacity = math.floor((width - GAME_ICON_SIZE) / GAME_ICON_SPACING)
	if capacity > 0 and visual.accounts and (not db or db:Get("showMultiAccountInfo", true)) then
		local seen = {}
		if primary then seen[primary] = true end
		for _, account in ipairs(visual.accounts) do
			local client = account.clientProgram
			if not seen[client] then
				seen[client] = true
				cell.additionalGameIcons = cell.additionalGameIcons or {}
				local icon = cell.additionalGameIcons[additional + 1]
				if not icon then
					icon = cell:CreateTexture(nil, "ARTWORK")
					icon:SetSize(GAME_ICON_SIZE, GAME_ICON_SIZE)
					icon:SetPoint("LEFT", cell.icon, "LEFT", (additional + 1) * GAME_ICON_SPACING, 0)
					cell.additionalGameIcons[additional + 1] = icon
				end
				friends:SetFriendGameIcon(icon, record, GAME_ICON_SIZE, account)
				if icon:IsShown() then
					additional = additional + 1
					if counts then ShowGameAccountBadge(cell, icon, counts[client], accent) end
				end
				if additional == capacity then break end
			end
		end
	end

	local stripWidth = GAME_ICON_SIZE + additional * GAME_ICON_SPACING
	local iconOffset = PositionCellIcon(cell.icon, width, stripWidth, alignment)
	local picker = GetAccountPicker(cell, row, friends)
	if picker then
		picker:ClearAllPoints()
		picker:SetPoint("TOPLEFT", cell.icon)
		picker:SetSize(stripWidth, GAME_ICON_SIZE)
		ClipButtonHitRect(picker, left + iconOffset, stripWidth, available)
	end
end

local function LayoutMultiAccountCell(cell, row, friends, palette, width, left, available, alignment, color)
	local accounts = row.tableVisual and row.tableVisual.accounts
	if not accounts or #accounts < 2 then return end
	local picker = GetAccountPicker(cell, row, friends)
	if not (picker or row.tablePreview) then return end

	local accent = palette and palette.accent or { 1, 0.82, 0 }
	cell.text:SetText("+" .. (#accounts - 1))
	cell.text:SetTextColor(color and color.r or accent[1], color and color.g or accent[2],
		color and color.b or accent[3], color and color.a or 1)
	if picker then
		local hitWidth = math.min(width, 40)
		picker:ClearAllPoints()
		local hitOffset = AlignmentOffset(width, hitWidth, alignment)
		picker:SetPoint("LEFT", hitOffset, 0)
		picker:SetSize(hitWidth, 20)
		ClipButtonHitRect(picker, left + hitOffset, hitWidth, available)
	end
end

local function GetCellText(cell, wrap)
	-- Keep the wrap mode fixed for each FontString. Reconfiguring a region
	-- that has already drawn the same text can leave its old line layout visible.
	local key = wrap and "wrappedText" or "singleLineText"
	local text = cell[key]
	if not text then
		text = cell:CreateFontString(nil, "ARTWORK", "BetterFriendlistFriendsFontNormal")
		text:SetWordWrap(wrap)
		text:SetNonSpaceWrap(wrap)
		text:SetMaxLines(wrap and 0 or 1)
		text:SetJustifyV(wrap and "TOP" or "MIDDLE")
		text:SetPoint("TOPLEFT", 5, wrap and -4 or 0)
		cell[key] = text
	end
	if cell.text and cell.text ~= text then cell.text:Hide() end
	cell.text = text
	return text
end

function TableView:LayoutRow(row, host)
	local context, visual = row.tableContext, row.tableVisual
	local ui, friends = BFL:GetModule("FriendsUI"), host.renderer or BFL:GetModule("FriendsList")
	local db = friends and friends.settingsSampleDB or BFL:GetModule("DB")
	local tagChips = BFL:GetModule("TagChips")
	local palette = ui and ui.GetModernThemeColors and ui:GetModernThemeColors()
	local baseColor = palette and palette.text or { 0.9, 0.9, 0.9, 1 }
	local nameColor = CellColor(db, "fontColorFriendName", baseColor)
	local infoColor = CellColor(db, "fontColorFriendInfo", baseColor)
	local disabledColor = palette and palette.disabledText or { 0.5, 0.5, 0.5, 1 }
	local actionGutter = host.actionGutter or ACTION_GUTTER
	if row.tableActionGutter ~= actionGutter then
		row.tableActionGutter = actionGutter
		row.tableClip:SetPoint("BOTTOMRIGHT", -actionGutter, 0)
	end
	local rowWidth = row:GetWidth()
	local available = math.max(1, rowWidth - actionGutter)
	local geometry = host.geometry or EMPTY_GEOMETRY
	local height = self:GetRowHeight(host.view, row.tableRecord, available, geometry, context, nil, visual, friends)
	if row:GetHeight() ~= height then row:SetHeight(height) end
	local hasFavoriteColumn = host.hasFavoriteColumn
	if hasFavoriteColumn == nil then
		for _, entry in ipairs(geometry) do
			if entry.column.id == "favorite" then hasFavoriteColumn = true; break end
		end
	end

	for index, entry in ipairs(geometry) do
		local cell = row.tableCells[index]
		local width = entry.width
		local left = entry.x - host.offset
		if left >= available or left + width <= 0 then
			if cell then cell:Hide() end
		else
			if not cell then
				cell = CreateFrame("Frame", nil, row.tableClip)
				cell:SetClipsChildren(true)
				cell.icon = cell:CreateTexture(nil, "ARTWORK")
				cell.icon:SetSize(18, 18)
				cell.status = cell.icon
				row.tableCells[index] = cell
				row.tableLastCell = math.max(row.tableLastCell or 0, index)
			end
			if cell.tableLeft ~= left then
				cell:SetPoint("TOPLEFT", row.tableClip, "TOPLEFT", left, 0)
				cell.tableLeft = left
			end
			if cell.tableWidth ~= width or cell.tableHeight ~= height then
				cell:SetSize(width, height)
				cell.tableWidth, cell.tableHeight = width, height
			end

			local column = entry.column
			local id = not column.format and column.id
			if cell.columnID ~= id then
				cell.columnID = id
				cell.lastStatusVisual = nil
				cell.icon:SetTexCoord(0, 1, 0, 1)
				cell.icon:SetAlpha(1)
				cell.icon.BFLTitleIconAppliedKey, cell.icon.BFLTitleIconRequestKey = nil, nil
			end
			local wrap = column.wrap == true
			local alignment = column.alignment or (CENTERED_COLUMNS[id] and "CENTER" or "LEFT")
			local markerInset = GetFavoriteNameInset(id, width, visual, hasFavoriteColumn)
			local showFavorite = markerInset > 0 or (visual.favorite and id == "favorite" and width >= 18)
			local showText = width > 10 and id ~= "status" and id ~= "class" and id ~= "faction"
				and id ~= "favorite" and not (id == "tags" and tagChips)
			local value, text
			if showText then
				text = GetCellText(cell, wrap)
				ApplyCellFont(text, entry.font)
				local textWidth, textHeight = math.max(1, width - 10 - markerInset), wrap and 0 or height
				if text.tableWidth ~= textWidth then text:SetWidth(textWidth); text.tableWidth = textWidth end
				-- Wrapped text uses its natural height, even if the cell is clipped.
				if text.tableHeight ~= textHeight then text:SetHeight(textHeight); text.tableHeight = textHeight end
				if text.tableAlignment ~= alignment then text:SetJustifyH(alignment); text.tableAlignment = alignment end
				value = id == "accountdetails" and "" or self:Cell(column, context)
				if row.tableConnected == false or column.fontColor then value = WithoutTextColor(value) end
				if text.tableValue ~= value then text:SetText(value); text.tableValue = value end
				local color = row.tableConnected == false and disabledColor or column.fontColor or (id == "name" and nameColor or infoColor)
				text:SetTextColor(color.r or color[1], color.g or color[2], color.b or color[3], color.a or color[4] or 1)
				text:Show()
			elseif cell.text then
				cell.text:Hide()
			end

			if showFavorite then
				LayoutFavorite(cell, friends, db, markerInset > 0 and text or nil, value, wrap, alignment, width)
			elseif cell.favoriteIcon then
				cell.favoriteIcon:Hide()
			end
			cell.icon:Hide()
			if cell.additionalGameIcons then
				for _, icon in ipairs(cell.additionalGameIcons) do icon:Hide() end
			end
			if cell.accountBadges then
				for _, badge in pairs(cell.accountBadges) do badge:Hide() end
			end
			if cell.accountPicker then cell.accountPicker:Hide() end
			if id ~= "tags" and cell.tagChips then for _, chip in ipairs(cell.tagChips) do chip:Hide() end end

			if width >= 18 and id == "status" then
				local state = context.status
				local suffix = state == FRIENDS_LIST_OFFLINE and "Offline" or state == DND and "DnD" or state == AFK and "Away" or "Online"
				if friends and friends.SetFriendStatusVisual then friends:SetFriendStatusVisual(cell, "Interface\\FriendsFrame\\StatusIcon-" .. suffix)
				else cell.icon:SetTexture("Interface\\FriendsFrame\\StatusIcon-" .. suffix) end
				PositionCellIcon(cell.icon, width, 18, alignment)
				cell.icon:Show()
			elseif width >= 18 and id == "class" then
				if BFL.ClassUtils:ApplyClassIcon(cell.icon, visual.classFile, db, true) then
					PositionCellIcon(cell.icon, width, 18, alignment)
					cell.icon:Show()
				end
			elseif width >= 18 and id == "faction" then
				local faction = context.faction
				if faction == "Alliance" or faction == "Horde" then
					cell.icon:SetTexture("Interface\\FriendsFrame\\PlusManz-" .. faction)
					PositionCellIcon(cell.icon, width, 18, alignment)
					cell.icon:Show()
				end
			elseif id == "game" and text then
				LayoutAccountControls(cell, row, friends, db, palette, width, left, available, alignment)
			elseif id == "accountdetails" and text then
				local color = row.tableConnected ~= false and column.fontColor or nil
				if row.tableConnected == false then
					color = { r = disabledColor[1], g = disabledColor[2], b = disabledColor[3], a = disabledColor[4] }
				end
				LayoutMultiAccountCell(cell, row, friends, palette, width, left, available, alignment, color)
				-- The account control owns the text while it is present.
				text.tableValue = nil
			elseif id == "tags" and tagChips then
				local chipStyle = entry.chipStyle
				local chipTop = wrap and 4 or math.max(4, (height - entry.chipHeight) / 2)
				tagChips:LayoutCellTags(visual.tags, width - 10, wrap, cell, 5, chipTop, nil, alignment,
					chipStyle, row.tableConnected == false and disabledColor or nil)
			end
			cell:Show()
		end
	end
	for index = #geometry + 1, row.tableLastCell or 0 do
		local cell = row.tableCells[index]
		if cell then cell:Hide() end
	end
	row.tableLaidOutWidth, row.tableLaidOutHeight = rowWidth, height
end

function TableView:InitializeRow(row, host, context, visual)
	if not row.tableCells then
		row.tableCells = {}
		row.tableClip = CreateFrame("Frame", nil, row)
		row.tableClip:SetPoint("TOPLEFT")
		row.tableClip:SetClipsChildren(true)
		row.tableLine = row:CreateTexture(nil, "BACKGROUND")
		row.tableLine:SetPoint("BOTTOMLEFT"); row.tableLine:SetPoint("BOTTOMRIGHT"); row.tableLine:SetHeight(1)
		row.tableLine:SetColorTexture(0.5, 0.5, 0.5, 0.15)
	end
	row.tableContext, row.tableVisual = context, visual
	host.rows[row] = true
	self:LayoutRow(row, host)
end

function TableView:CreateSettingsSampleHost(renderer, width)
	local geometry, total = self:Geometry("friends", width)
	-- A passive preview keeps the chosen columns in view at the dock's width.
	if total > width then
		local scale = width / total
		for _, entry in ipairs(geometry) do
			entry.x, entry.width = entry.x * scale, entry.width * scale
		end
	end
	return { view = "friends", geometry = geometry, offset = 0, actionGutter = 0, rows = {}, renderer = renderer }
end

function TableView:RenderSettingsSampleHeader(parent, width)
	local frame = parent.tableSampleHeader
	if not frame then
		frame = CreateFrame("Frame", nil, parent)
		frame:SetClipsChildren(true)
		frame.headers = {}
		parent.tableSampleHeader = frame
	end
	local host = self:CreateSettingsSampleHost(nil, width)
	frame:SetSize(width, 24)
	LayoutPassiveHeaders(frame, frame.headers, host.geometry, host.offset)
	frame:Show()
	return frame
end

function TableView:RenderSettingsSampleRow(renderer, row, data)
	local friend = data.friend
	row.tablePreview, row.tableRecord = true, friend
	row.tableConnected = Read(friend, "connected", "boolean") == true
	row.friendData = not friend.bflSelf and friend or nil
	local context, _, visual = self:Context("friends", friend, data.groupId, renderer)
	BFL:GetModule("FriendsUI"):StyleFriendCard(row, renderer.settingsCache, friend.bflSelf and friend or nil)
	self:InitializeRow(row, renderer.sampleTableHost, context, visual)
end

function TableView:InstallCellTooltip(row, host)
	if row.tableHoverWatcher then return end
	local enter, leave = row:GetScript("OnEnter"), row:GetScript("OnLeave")
	local watcher = CreateFrame("Frame", nil, row)
	row.tableHoverWatcher = watcher
	local function Update()
		local x = CursorX(row) - row:GetLeft()
		local column
		if x >= 0 and x < row:GetWidth() - row.tableActionGutter then
			x = x + host.offset
			for _, entry in ipairs(host.geometry or {}) do
				if x >= entry.x and x < entry.x + entry.width then column = entry.column; break end
			end
		end
		local modern = host.view == "friends" and BFL.UsesModernFriendTooltip and BFL:UsesModernFriendTooltip()
		if modern and column and not column.format then column = nil end
		local id = column and column.id or false
		if row.tableHoveredColumn == id then return end
		row.tableHoveredColumn = id
		if enter then enter(row) end
		local tooltip = BFL_Tooltip or GameTooltip
		if host.view == "friends" and tooltip.GetOwner and tooltip:GetOwner() ~= row then return end
		local text = column and self:Cell(column, row.tableContext or {})
		if column and column.id == "game" and row.tableContext.accountdetails and row.tableContext.accountdetails ~= "" then
			text = (text ~= "" and text .. "\n" or "") .. row.tableContext.accountdetails
		end
		if text and text ~= "" then
			tooltip:AddLine(self:Title(column) .. ": " .. text, 1, 1, 1, true)
			tooltip:Show()
		end
	end
	row:SetScript("OnEnter", function()
		row.tableHoveredColumn = nil
		Update()
		watcher:SetScript("OnUpdate", Update)
	end)
	row:SetScript("OnLeave", function()
		watcher:SetScript("OnUpdate", nil)
		row.tableHoveredColumn = nil
		if leave then leave(row) end
	end)
	watcher:SetScript("OnHide", function() watcher:SetScript("OnUpdate", nil); row.tableHoveredColumn = nil end)
end

function TableView:ReuseFriendRow(friends, row, data)
	-- The caller has verified the display cache and its provider. A recycled row,
	-- changed selection, or live action/time state still needs its own check.
	local friend = Safe(data.friend, "table")
	if not friend or row.elementData ~= data or row.tableRecord ~= friend or not row.tableContext
		or row.tableRosterVersion ~= BFL.FriendsListVersion or row.groupId ~= data.groupId
		or row.friendIndex ~= Read(friend, "index", "number") or row.tableRenderedUID ~= Read(friend, "uid")
		or row.tableConnected ~= (Read(friend, "connected", "boolean") == true)
		or row.tableLaidOutWidth ~= row:GetWidth() then
		return false
	end
	-- The frame's reported height can differ slightly from the requested layout height.
	local currentHeight, laidOutHeight = row:GetHeight(), row.tableLaidOutHeight
	if not currentHeight or not laidOutHeight or math.abs(currentHeight - laidOutHeight) > 0.001 then
		return false
	end
	local selected = friends.selectedFriend == friend or (friends.IsFriendSelected and friends:IsFriendSelected(row.tableRenderedUID))
		or (friends.selectedFriendUID ~= nil and friends.selectedFriendUID == row.tableRenderedUID)
	if row.bflSelected ~= selected then return false end
	local host = hosts[friends.scrollBox]
	if not host then return false end
	if host.showsLastOnline and not row.tableConnected
		and row.tableContext.lastonline ~= RelativeTime(Read(friend, "lastOnlineTime", "number")) then
		return false
	end
	local ui = BFL:GetModule("FriendsUI")
	if row.travelPassButton and ui:GetFriendCardGroupState(friend) ~= row.bflFriendCardInGroup then
		return false
	end

	-- Recheck the native hit area after a hide, including modifier and lockdown changes.
	local menu = BFL:GetModule("NativeFriendMenu")
	if menu then menu:UpdateRow(friends, row, friend) end
	return true
end

function TableView:UpdateFriendRow(friends, row, data)
	local outer = BetterFriendsFrame.ScrollFrame
	local host = hosts[outer.ScrollBox] or self:Configure(outer, "friends", outer.ScrollBox, BetterFriendsFrame.MinimalScrollBar)
	local friend = data.friend
	if not Safe(friend, "table") then row:Hide(); return end
	local connected = Read(friend, "connected", "boolean") == true
	local isSelf = Read(friend, "bflSelf", "boolean") == true
	row.friendData, row.friendIndex, row.groupId = not isSelf and friend or nil, Read(friend, "index", "number"), data.groupId
	row.elementData = not isSelf and data or nil
	row.tableConnected, row.tableRecord = connected, friend
	row.tableRosterVersion, row.tableRenderedUID = BFL.FriendsListVersion, Read(friend, "uid")
	local uid
	if not isSelf then
		uid = friends:GetFriendUID(friend)
		friends:BindFriendRowActions(row, friend, uid)
	end
	for _, key in ipairs({ "Name", "Info", "status", "gameIcon" }) do if row[key] then row[key]:Hide() end end
	local context, _, visual = self:Context("friends", friend, data.groupId)
	if not isSelf and not row.dragOverlay then
		row.dragOverlay = row:CreateTexture(nil, "OVERLAY"); row.dragOverlay:SetAllPoints(); row.dragOverlay:SetColorTexture(1, 0.82, 0, 0.25); row.dragOverlay:Hide()
	end
	local selected = not isSelf and (friends.selectedFriend == friend or (friends.IsFriendSelected and friends:IsFriendSelected(uid))
		or (friends.selectedFriendUID ~= nil and friends.selectedFriendUID == uid))
	friends:SetButtonSelectionVisual(row, selected)
	if selected and friends.selectedFriendUID then friends.selectedButton = row end
	local ui = BFL:GetModule("FriendsUI")
	row.bflControlRowHeight = self:RowHeight()
	ui:StyleFriendCard(row, nil, isSelf and friend or nil)
	if row.travelPassButton then
		row.travelPassButton.bflFriendAction = row.bflFriendAction
		row.travelPassButton:ClearAllPoints(); row.travelPassButton:SetPoint("RIGHT", -4, 0)
	end
	-- Set the cell geometry after styling the card and invitation action.
	self:InitializeRow(row, host, context, visual)
	if not isSelf then
		self:InstallCellTooltip(row, host)
		local menu = BFL:GetModule("NativeFriendMenu")
		if menu and not friends.settingsSample then menu:UpdateRow(friends, row, friend) end
	end
	row:Show()
end

function TableView:UpdateRecentRow(recent, row, data)
	local frame = BetterFriendsFrame.RecentAlliesFrame
	local host = hosts[frame.ScrollBox] or self:Configure(frame, "recent_allies", frame.ScrollBox, frame.ScrollBar)
	-- Retain the established recent-ally handlers and action state, replacing layout only.
	local normalized = recent:NormalizeAlly(data)
	if not normalized then row:Hide(); return end
	recent:InitializeEntry(row, normalized, true)
	row.tableConnected = normalized.stateData.isOnline == true
	row.tableRecord = { type = "wow", connected = row.tableConnected, name = normalized.characterData.fullName or normalized.characterData.name }
	row.friendData = row.tableRecord
	if not row.tableHighlightBound then
		-- Keep Modern's highlight independent of the compatibility regions.
		row:SetHighlightTexture(row.highlight, "ADD")
		row.tableHighlightBound = true
	end
	BFL:GetModule("FriendsList"):SetButtonSelectionVisual(row, frame.selectedEntry == row)
	BFL:GetModule("FriendsUI"):StyleFriendCard(row)
	-- Button states can re-show the normal region; alpha keeps it invisible
	-- without clearing its native slot with an invalid nil TextureAsset.
	row.NormalTexture:SetAlpha(0)
	row.NormalTexture:SetColorTexture(0, 0, 0, 0)
	row.NormalTexture:Hide()
	if row.HighlightTexture and row.HighlightTexture ~= row.highlight then row.HighlightTexture:Hide() end
	row.CharacterData:Hide(); row.OnlineStatusIcon:Hide()
	local context, _, visual = self:Context("recent_allies", normalized)
	self:InitializeRow(row, host, context, visual)
	self:InstallCellTooltip(row, host)
end
