-- Exercise the Settings dock independently of live notification handling.
local root = (arg[1] or "."):gsub("[/\\]$", "")
local function NoOp() end
local db, notifications = {}, { editing = true }
function db:Get(key) return self[key] end
local modules = { Notifications = notifications, DB = db, FriendsList = {} }
local BFL = { L = {
	NOTIF_NOW_ONLINE = "%s online", NOTIF_NOW_OFFLINE = "%s offline",
	FRIEND_TAGS_EDITOR_PREVIEW = "Preview", ONLINE_STATUS = "Online", OFFLINE_STATUS = "Offline",
	TAB_QUICK_JOIN = "Quick_Join", ACTIVITY_DUNGEON = "Dungeon",
	NOTIF_OFF = "Off", SETTINGS_THEME_BLIZZARD = "Blizzard", SETTINGS_THEME_CUSTOM = "Custom",
	SETTINGS_FORMAT_FIELD_COLOR_AUTOMATIC = "Automatic color", SETTINGS_THEME_HEADER = "Theme",
	FRIEND_TAGS_BLIZZARD_TANK = "Tank", FRIEND_TAGS_BLIZZARD_HEALER = "Healer", LFG_ACTIVITY = "Dungeon Finder",
}, IsMainline = true }
function BFL:GetModule(name) return modules[name] end
function BFL:RegisterModule(name, module) modules[name] = module; return module end
function BFL:GetEffectiveTheme() return "blizzard" end
function BFL:IsSecret() return false end
BFL_LOCALE, BFL_LOCALE_ENUS = {}, {}

local function Load(path)
	assert(loadfile(root .. "/BetterFriendlist_Settings/" .. path .. ".lua"))("BetterFriendlist_Settings", BFL)
end
Load("Data/LegacySettingsCatalog")
Load("Modules/LegacySettingsSocialSamples")
Load("Modules/LegacySettingsReview")
SlashCmdList = {}
assert(loadfile(root .. "/Utils/ClassicCompat.lua"))("BetterFriendlist", BFL)
assert(loadfile(root .. "/Utils/ClassUtils.lua"))("BetterFriendlist", BFL)
RAID_CLASS_COLORS = { MAGE = { r = 63 / 255, g = 199 / 255, b = 235 / 255 } }
assert(loadfile(root .. "/Modules/NotificationToast.lua"))("BetterFriendlist", BFL)
local review = modules.LegacySettingsReview
local catalog = BFL.LegacySettingsCatalog
local function Frame(parent)
	local frame = {
		shown = true, parent = parent, ClearAllPoints = NoOp, SetVerticalScroll = NoOp, SetFrameLevel = NoOp,
		SetAllPoints = NoOp, SetBackdrop = NoOp, SetBackdropColor = NoOp, SetBackdropBorderColor = NoOp,
		SetJustifyH = NoOp, SetWordWrap = NoOp, SetNonSpaceWrap = NoOp, SetMaxLines = NoOp, SetColorTexture = NoOp,
		SetTexture = NoOp, SetTexCoord = NoOp, SetDesaturated = NoOp, SetTextColor = NoOp,
		CreateTexture = Frame, CreateFontString = Frame, SetFontObject = NoOp, SetVertexColor = NoOp,
		SetRotation = NoOp, GetTop = NoOp, GetBottom = NoOp,
	}
	function frame:GetNumPoints() return 0 end
	function frame:SetScript(_, handler) assert(not handler, "Interactive sample script") end
	function frame:SetParent(owner) self.parent = owner end
	function frame:GetParent() return self.parent end
	function frame:GetFrameLevel() return 1 end
	function frame:Show() self.shown = true end
	function frame:Hide() self.shown = false end
	function frame:SetShown(value) self.shown = value end
	function frame:IsShown() return self.shown end
	function frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
	function frame:SetSize(width, height) self.width, self.height = width, height end
	function frame:SetWidth(width) self.width = width end
	function frame:GetWidth() return self.width end
	function frame:SetHeight(height) self.height = height end
	function frame:GetHeight() return self.height end
	function frame:SetPoint(point, target, _, _, y)
		self.point, self.target = point, target
		if point == "TOPLEFT" then self.topOffset = y end
	end
	function frame:SetScale(scale) self.scale = scale end
	function frame:SetText(text) self.text = text end
	function frame:GetText() return self.text end
	function frame:SetFontObject(font) self.font = font end
	function frame:SetShadowOffset(x, y) self.shadow = y end
	function frame:SetShadowColor() end
	function frame:SetJustifyH(align) self.align = align end
	function frame:SetTextColor(r, g, b) self.rgb = { r, g, b } end
	function frame:SetWordWrap(wrap) self.wrap = wrap end
	function frame:SetMaxLines(limit) self.limit = limit end
	function frame:SetTexture(texture) self.texture = texture end
	function frame:SetColorTexture(r, g, b) self.r, self.g, self.b, self.texture = r, g, b, nil end
	function frame:EnableMouse(enabled) self.mouse = enabled end
	function frame:GetChildren() return self.child end
	function frame:IsObjectType(kind) return kind == "Frame" end
	return frame
end
function CreateFrame(kind, name, parent)
	assert(not name and parent, "Settings created a live toast")
	parent.child = Frame(parent)
	if kind == "Button" and review.content and parent == review.content.GeneralTab then
		local header = parent.child
		header:SetWidth(400)
		function header:SetScript(event, handler) self[event] = handler end
		function header:Click() self:OnClick() end
		function header:SetHighlightTexture(texture) self.highlight = texture end
		function header:GetHighlightTexture() return self.highlight end
	end
	return parent.child
end

local selected
function notifications:CanSelect() return false end
function notifications:Clear()
	assert(self.editing, "Navigation cleared live notifications")
	self.editing = nil
end
local previewMethod = notifications.Preview
function notifications:Preview(online) selected = online end
BFL.SettingsComponents = {}
function BFL.SettingsComponents:CreateButton(parent, label, callback)
	local button = Frame(parent)
	button.click = callback
	function button:HookScript(event, handler) self[event] = handler end
	function button:GetFontString() return self end
	function button:GetStringWidth() return 75 end
	return button
end
local pending
local function NewTimer(delay, callback)
	assert(delay == 0 and not pending, "Only the shared, coalesced Settings refresh is expected")
	pending = callback
	return { Cancel = function() pending = nil end }
end
C_Timer = { NewTimer = NewTimer }
local function Flush()
	local render = assert(pending, "No Settings refresh scheduled")
	pending = nil
	render()
end
review.active, review.route = true, "notifications"
review.settings = { editingQuickJoinLines = false, GetLegacyTabAvailability = function() return true end }
review.sample = assert(catalog.pages.notifications.sample)
review.sampleWidgets, review.sampleHeightLimit = {}, 300
review.preview, review.previewShell, review.previewTitle = Frame(), Frame(), Frame()
review.previewNote, review.sampleNext, review.hoverHelp = Frame(), Frame(), Frame()
review.hoverHelp.scroll = Frame()
review.LayoutSettingHelp = review.UpdateComparisonHighlight
review.RefreshHeight, review.ApplyModernSettingSelection = NoOp, NoOp
review.ClearFocus, review.UpdatePinnedSettingHighlight, review.UpdateSettingHelpPinButton = NoOp, NoOp, NoOp
review.preview:SetWidth(432)
review:QueueSample()
review:QueueSample()
assert(not review.preview.socialSamples)
Flush()
local scene = review.preview.socialSamples.notifications
local toast = scene.rows[1]
assert(toast.title.text:match(" online$") and toast.mouse == false and toast.child.mouse == false)
assert(toast.point == "CENTER" and toast.target == scene and toast.scale == 1)
assert(not review.sampleNext.shown and not review.previewNote.shown and not review.sampleContext)
assert(review.previewTitle.text == "Preview · Online")
review.previewShell.TitleContainer, review.previewRule = Frame(review.previewShell), Frame()

local function Guide(...)
	local row, keys = Frame(), {}
	row.BFL_SearchLabels, row.BFL_SettingSlotCount = { ... }, select("#", ...)
	for _, key in ipairs(row.BFL_SearchLabels) do keys[key:lower()] = key end
	review:BindSettingHelp(row, keys, "NOTIF_TITLE")
	return row
end
local actions = review.toastTests.buttons
local function CheckActions(quick)
	for i = 1, 3 do
		local visible = actions[i] and actions[i]:IsVisible() or false
		assert(visible == ((i == 3) == quick), "Unexpected test action visibility for button " .. i)
	end
end
CheckActions(false)
actions[1].click()
assert(selected == true)
actions[2].click()
assert(selected == false)
actions[2].OnEnter()
Flush()
assert(toast.title.text:match(" offline$"))
assert(review.toastTitle:IsVisible() and review.toastTitle.text == "Preview · Offline")
assert(not review.previewTitle:IsShown() and not review.previewRule:IsShown())
actions[2].OnLeave()
Flush()
local tests = Guide("NOTIF_ONLINE", "NOTIF_OFFLINE")
review:ShowSettingHelp(tests, 2)
Flush()
assert(toast.title.text:match(" offline$") and not review:GetComparison())
local color = Guide("NOTIF_OFF_COLOR")
review:ToggleSettingHelpPin(color, 1)
assert(not pending and review.favoriteHighlight.target == toast.stripe, "Same event should not repaint")
review:ShowSettingHelp(tests, 1)
assert(not pending and toast.title.text:match(" offline$"), "Pinned preview changed on hover")
-- Run real navigation and page cleanup with a minimal GeneralTab cache.
local general, builds = Frame(), 0
local controls, focus
review.scroll = Frame()
function review:Focus(frame) focus = frame end
review.content, review.search = { GeneralTab = general }, Frame()
review.search.ClearFocus, review.UpdateNavigation, review.ResetScroll = NoOp, NoOp, NoOp
review.pageFrame, review.detailsButton, review.helpButtons = Frame(), Frame(), {}
local layout = review.Layout
function review:Layout()
	self.preview:Show()
	self:QueueSample()
end
function review.settings:SelectCategory(category)
	assert(category == 1)
	if not general.BFL_BuiltSettingsPage then
		builds = builds + 1
		general.BFL_BuiltSettingsPage = { quick = self.editingQuickJoinLines }
		-- Supply the original sections in catalog order. Let the real review
		-- bind their help IDs, regroup the rows and route search hits.
		general.components, controls = {}, {}
		for _, section in ipairs({
			"NOTIF_TITLE", "NOTIF_SOUNDS", "NOTIF_FRAME", "NOTIF_TEXT", "NOTIF_FONTS", "NOTIF_COLORS",
		}) do
			for _, key in ipairs(catalog.search.notifications[section]) do
				local quick = catalog.toastTabs[key]
				if (quick == nil or quick == self.editingQuickJoinLines) and not key:match("^NOTIF_TEST_") then
					local row = Frame(general)
					row:SetSize(400, 24)
					row.BFL_SearchLabels = { BFL.L[key] or key }
					if key == section then row.BFL_LegacySectionKey, row.BFL_SettingsSectionHeader = section, true end
					general.components[#general.components + 1], controls[key] = row, row
				end
			end
		end
	end
	assert(general.BFL_BuiltSettingsPage.quick == self.editingQuickJoinLines, "Reused the wrong GeneralTab")
	review:OnBuilt(general)
end
general.BFL_BuiltSettingsPage = { quick = false }
actions[2].OnEnter()
review:Navigate("notifications", { toastQuickJoin = true })
assert(not review.pinnedGuideID and not review.guideEntry and not review.toastVariant and builds == 1)
assert(not notifications.editing, "Previous tab's position editor remained open")
local headers = review.sectionRows
local tip = Frame()
BFL_Tooltip = tip
function tip:GetOwner() return self.owner end
function tip:SetOwner(owner) self.owner, self.rows = owner, {} end
function tip:AddDoubleLine(key, value) self.rows[#self.rows + 1] = { key, value } end
function tip:AddLine(text) self.body = text end
assert(controls.NOTIF_DURATION:IsVisible() and controls.NOTIF_SOUND_QUICK_JOIN:IsVisible())
assert(controls.SETTINGS_FONT_SHADOW:IsVisible())
assert(not controls.NOTIF_WIDTH:IsShown() and not controls.NOTIF_QUICK_JOIN_COLOR:IsShown())
assert(headers.NOTIF_FRAME.summary.text == "BetterFriendlist  ·  340 × 80  ·  100%")
assert(headers.NOTIF_COLORS.summary.text == "Theme")
local initial = headers.NOTIF_COLORS.chips
assert(initial[1]:IsVisible() and initial[1].r == 0.8 and initial[2].texture:find("DialogBox"))
assert(initial[3]:IsVisible() and initial[3].g == 0.82 and not initial[4]:IsShown())
assert(headers.NOTIF_LINE1.summary.text == "%default%")
headers.NOTIF_LINE1.defaultFormat = function() return "%name%" end
review:RefreshToastLines()
assert(headers.NOTIF_LINE1.summary.text == "%default%  (%name%)")
db.toastQuickJoinOpacity, db.toastQuickJoinShowIcon = 65, true
headers.NOTIF_FRAME:OnEnter()
assert(tip.body == headers.NOTIF_FRAME.summary.text and tip.rows[1][2] == "65%")
headers.NOTIF_FRAME:Click()
assert(not tip:IsShown())
db.toastQuickJoinOpacity, db.toastQuickJoinShowIcon = nil, nil
headers.NOTIF_COLORS:Click()
assert(not headers.NOTIF_FRAME.summary:IsShown() and not headers.NOTIF_COLORS.summary:IsShown())
db.toastQuickJoinWidth, db.toastQuickJoinScale = 392, 85
headers.NOTIF_FRAME:Click()
assert(headers.NOTIF_FRAME.summary.text == "BetterFriendlist  ·  392 × 80  ·  85%")
headers.NOTIF_FRAME:Click()
db.toastQuickJoinWidth, db.toastQuickJoinScale = nil, nil
assert(controls.NOTIF_WIDTH:IsVisible() and controls.NOTIF_QUICK_JOIN_COLOR:IsVisible())
review:ToggleSettingHelpPin(controls.NOTIF_QUICK_JOIN_COLOR, 1)
assert(review.pinnedGuideID)
db.toastQuickJoinColors = { online = { r = 0.1, g = 0.4, b = 0.8 } }
headers.NOTIF_COLORS:Click()
local chips = headers.NOTIF_COLORS.chips
assert(chips[3]:IsVisible() and chips[3].b == 0.8 and not chips[4]:IsShown())
assert(headers.NOTIF_COLORS.summary.text == "Custom")
headers.NOTIF_COLORS:OnEnter()
assert(#tip.rows == 3 and tip.rows[3][2] == "#1A66CC" and tip.rows[3][1] == "NOTIF_QUICK_JOIN_COLOR")
headers.NOTIF_COLORS:OnLeave()
assert(not tip:IsShown())
headers.NOTIF_COLORS:Click()
assert(not chips[3]:IsShown())
db.toastQuickJoinColors = nil
headers.NOTIF_COLORS:Click()
assert(headers.NOTIF_COLORS.summary.text == "Theme" and chips[3]:IsVisible() and chips[3].g == 0.82)
db.toastQuickJoinColors = { border = { r = 0.6, g = 0.5, b = 0.4 } }
review:RefreshToastColors()
assert(chips[1]:IsVisible() and chips[1].r == 0.6, "Late picker change missing")
db.toastQuickJoinColors = nil
review:RefreshToastColors()
assert(chips[1]:IsShown() and chips[1].r == 0.8, "Cancel after collapse left a stale swatch")
local theme = BFL.GetEffectiveTheme
function BFL:GetEffectiveTheme() return "custom" end
modules.SkinEngine = { colors = { popup = { 0.22, 0.12, 0.34 }, border = { 0.3, 0.4, 0.5 }, accent = { 1, 0, 0.1 } } }
review:RefreshToastColors()
assert(chips[1].g == 0.4 and chips[2].r == 0.22 and not chips[2].texture and chips[3].b == 0.1)
assert(not db.toastQuickJoinColors, "Resolving a theme created an override")
BFL.GetEffectiveTheme, modules.SkinEngine = theme, nil
assert(not review.pinnedGuideID and not review.guideEntry)
local manager = BFL.FontManager
BFL.FontManager = {
	ResolveFontPath = function(_, face) return face or "default" end,
	GetOrCreateFontFamily = function(_, path, size, flags) return { path = path, size = size, flags = flags } end,
}
db.toastQuickJoinSize1, db.toastQuickJoinSize3 = 28, 8
db.toastQuickJoinFontFlags1, db.toastQuickJoinFontShadow = "THICKOUTLINE", true
db.toastQuickJoinColors = { line1 = { r = 0.1, g = 0.2, b = 0.3 } }
db.fontFriendName, db.fontFriendInfo = "names", "details"
for i = 1, 3 do
	local header = headers["NOTIF_LINE" .. i]
	assert(header:IsVisible() and not controls["NOTIF_LINE" .. i]:IsShown())
	header:Click()
	local previous = header
	assert(not header.summary:IsShown())
	assert(header:GetHeight() == 30, "Expanded section retained its large preview height")
	for _, field in ipairs({ "LINE", "WRAP", "SIZE", "FLAGS", "COLOR" }) do
		local key = "NOTIF_" .. field .. i
		local row = controls[key]
		assert(row:IsVisible() and row.target == previous and review.guideRowsByFrame[row], key)
		previous = row
	end
	local key = "toastQuickJoinLine" .. i
	db[key] = i == 1 and "fmt:%name% |Tfoo|t" or i == 2 and "none" or "activity"
	header:Click()
	assert(header.summary:IsVisible())
	assert(header.summary.text == ({ "%name% ||Tfoo||t", "Off", "%activity%" })[i])
	assert(header.summary.align == "RIGHT" and header.summary.limit == 1 and not header.summary.wrap)
	assert(header.summary.font.path == (i == 1 and "names" or "details") and header.summary.shadow == -1)
	if i == 1 then
		assert(header.summary.font.flags == "THICKOUTLINE" and header.summary.font.size == 28)
		assert(header:GetHeight() >= 38 and header.summary.rgb[3] == 0.3)
		header:Click()
		assert(header:GetHeight() == 30 and not header.summary:IsShown())
		header:Click()
	elseif i == 3 then
		assert(header:GetHeight() == 30 and header.summary.font.size == 8)
	end
	header:OnEnter()
	assert(tip.body == header.summary.text)
	header:OnLeave()
	db[key] = nil
	assert(not previous:IsShown() and not review.guideRowsByFrame[previous])
end
assert(controls.NOTIF_WIDTH:IsVisible() and not controls.NOTIF_QUICK_JOIN_COLOR:IsShown())
Flush()
CheckActions(true)
assert(review.toastTitle.text == "Preview · Quick_Join")
actions[3].click()
assert(selected == "quickJoin", "Quick Join test requires a live Social Queue")
assert(toast.status.text == "Dungeon Finder · Tank, Healer" and toast.detail.text == BFL.L.ACTIVITY_DUNGEON)
review:ToggleSettingHelpPin(Guide("NOTIF_QUICK_JOIN_COLOR"), 1)
Flush()
assert(review.favoriteHighlight.target == toast.stripe and toast.detail.text == BFL.L.ACTIVITY_DUNGEON)
review:Navigate("notifications", { key = "NOTIF_SIZE2", section = "NOTIF_FONTS" })
Flush()
assert(builds == 1 and not review.pinnedGuideID and review.settings.editingQuickJoinLines)
assert(focus == controls.NOTIF_SIZE2 and controls.NOTIF_LINE2:IsVisible() and not controls.NOTIF_LINE1:IsShown())
review:ShowSettingHelp(controls.NOTIF_SIZE2)
assert(toast.detail.text == BFL.L.ACTIVITY_DUNGEON and review.favoriteHighlight.target == toast.detail)
review:Navigate("notifications", { toastQuickJoin = false })
Flush()
CheckActions(false)
assert(builds == 2 and toast.title.text:match(" online$"))
assert(controls.NOTIF_WIDTH:IsVisible() and controls.NOTIF_COLOR2:IsVisible())
assert(not controls.NOTIF_OFF_COLOR:IsShown())
local first = review.sectionRows.NOTIF_LINE1
assert(first:GetHeight() == 30 and first.summary.font.size == 14 and first.summary.shadow == 0)
assert(first.summary.rgb[2] == 0.82, "Closed header leaked Quick Join font or color")
BFL.FontManager = manager
db.fontFriendName, db.fontFriendInfo, db.toastQuickJoinColors = nil, nil, nil
db.toastQuickJoinSize1, db.toastQuickJoinSize3 = nil, nil
db.toastQuickJoinFontFlags1, db.toastQuickJoinFontShadow = nil, nil
first.defaultFormat = function() return db.toastStyle == "blizzard" and "%name%" or "%summary%" end
review:RefreshToastLines()
assert(first.summary.text == "%default%  (%summary%)")
db.toastStyle = "blizzard"
review:RefreshToastLines()
assert(first.summary.text == "%default%  (%name%)", "Old style kept after changing the frame")
db.toastStyle = nil
review.sectionRows.NOTIF_COLORS:OnEnter()
assert(#tip.rows == 4 and tip.rows[4][1] == "NOTIF_OFF_COLOR")
assert(tip.rows[4][2] == "Theme  #8F949C" and review.sectionRows.NOTIF_COLORS.chips[4].b == 0.61)
review.sectionRows.NOTIF_COLORS:OnLeave()
review.Layout = layout

-- Reuse the same inert child across scale changes, both dock limits and reopen.
notifications.editing = true
db.toastScale, db.toastStyle, db.toastLine2 = 50, "blizzard", "character"
review:QueueSample()
Flush()
assert(toast.scale == 0.5 and scene.height == toast.height * toast.scale)
assert(toast.detail.text == "|cff3fc7ebSelya|r" and not toast.stripe.shown)
db.colorClassNames = false
review:QueueSample()
Flush()
assert(toast.detail.text == "Selya")
db.colorClassNames = true
db.toastWidth, db.toastHeight, db.toastScale = 600, 180, 150
review.preview:SetWidth(280)
review:QueueSample()
Flush()
assert(toast.scale == (280 - 16) / db.toastWidth)
for _, limit in ipairs({ 100, 80 }) do
	review.sampleHeightLimit = limit
	review:QueueSample()
	Flush()
	assert(toast.scale > 0 and review.preview.height <= limit and review.toastTests.shown)
end
review:QueueSample()
review:ReleaseSample()
assert(not pending and not scene.shown and not review.toastTests.shown)
assert(not review.toastTitle:IsShown() and review.previewTitle:IsShown() and review.previewRule:IsShown())
review.preview:Show()
review:QueueSample()
Flush()
assert(scene.shown and scene.rows[1] == toast and toast.mouse == false and notifications.editing == true)

-- A closed or space-limited dock leaves only tooltips. The actions still
-- need a visible parent and space above the first scrollable setting.
local dock = { window = { content = Frame() }, RefreshSkinLevels = NoOp }
modules.SettingsPreviewDock = dock
dock.window.content:SetSize(280, 520)
function dock:Update(owner, detached)
	assert(detached)
	dock.window.content:SetShown(not self.collapsed)
	owner.preview:SetParent(dock.window.content)
	return dock.window.content, not self.collapsed
end
local inset = Frame()
inset:SetSize(450, 520)
review.frame, review.scroll, review.content = { MainInset = inset }, Frame(inset), Frame()
review.content.GeneralTab = general
review.sidebar, review.visibleNavRows, review.LayoutSupport = Frame(), {}, NoOp
review.sidebar:SetHeight(500)
review:Layout()
Flush()
CheckActions(false)
local fullTop = review.scroll.topOffset
dock.collapsed = true
review:Layout()
local bar = review.toastTests
assert(not review.preview:IsVisible() and bar:GetParent() == inset)
CheckActions(false)
assert(fullTop - review.scroll.topOffset >= bar.height * bar.scale, "Test actions overlap the first setting")
review:Navigate("notifications", { toastQuickJoin = true })
CheckActions(true)
assert(fullTop - review.scroll.topOffset >= bar.height * bar.scale, "Quick Join action overlaps settings")
selected = nil
actions[3].OnEnter()
actions[3].click()
actions[3].OnLeave()
assert(actions[3]:IsVisible() and selected == "quickJoin" and not pending, "Hidden preview received hover work")
review:ReleaseSample()
assert(not bar:IsVisible() and not pending)
dock.collapsed = false
review:Layout()
Flush()
CheckActions(true)
assert(review.scroll.topOffset == fullTop and bar:GetParent() == review.preview,
	"Opening the dock left the actions or an empty space above the settings")
assert(toast.detail.text == BFL.L.ACTIVITY_DUNGEON)
BFL.IsClassic, BFL.IsMainline = true, false
review:Navigate("notifications", { toastQuickJoin = true })
Flush()
assert(not review.settings.editingQuickJoinLines and review.toastTests == bar)
CheckActions(false)
notifications.Preview = previewMethod

review.Layout, review.ShowPageFrame, review.message = NoOp, NoOp, Frame()
local results, available, checks
function review:ListButton(i) results[i] = {}; return results[i] end
function notifications:CanSelect(key)
	assert(key == "toastQuickJoin")
	checks = checks + 1
	return available
end
local function Search(classic, enabled, query)
	results, checks, BFL.IsClassic, BFL.IsMainline, available = {}, 0, classic, not classic, enabled
	review:ShowResults(query)
	local hits = {}
	for _, item in ipairs(results) do
		local hit = item.settingHit
		if hit.route == "notifications" and hit.key then hits[hit.key] = hit end
	end
	assert(checks == 0, "Search depends on the live Social Queue")
	return hits
end
assert(not next(Search(true, true, "quick_join")))
local classic = Search(true, true, "notif_")
assert(not classic.NOTIF_FORMAT_SWITCH and classic.NOTIF_SOUND_ONLINE and classic.NOTIF_OFF_COLOR)
for _, enabled in ipairs({ true, false }) do
	local quick = Search(false, enabled, "quick_join")
	local presence = Search(false, enabled, "notif_")
	assert(presence.NOTIF_FORMAT_SWITCH.section == "NOTIF_TITLE")
	review:Navigate("notifications", assert(presence.NOTIF_COLOR3))
	assert(focus == controls.NOTIF_COLOR3 and controls.NOTIF_LINE3:IsVisible() and controls.NOTIF_SIZE3:IsVisible())
	for _, keys in ipairs({
		{ "TAB_QUICK_JOIN", "NOTIF_ONLINE" },
		{ "NOTIF_SOUND_QUICK_JOIN", "NOTIF_SOUND_OFFLINE" },
		{ "NOTIF_TEST_QUICK_JOIN", "NOTIF_TEST_ON", "TAB_QUICK_JOIN", "NOTIF_ONLINE" },
		{ "NOTIF_QUICK_JOIN_COLOR", "NOTIF_OFF_COLOR" },
	}) do
		notifications.editing = true
		review:Navigate("notifications", assert(quick[keys[1]]))
		assert(review.settings.editingQuickJoinLines and not notifications.editing, keys[1])
		assert(focus == controls[keys[3] or keys[1]] and focus:IsVisible(), keys[1])
		review:Navigate("notifications", assert(presence[keys[2]]))
		assert(not review.settings.editingQuickJoinLines, keys[2])
		assert(focus == controls[keys[4] or keys[2]] and focus:IsVisible(), keys[2])
	end
end
io.write("PASS: Notification tabs, groups, preview, hover, pinning, resizing, collapsed actions, reuse and search\n")
