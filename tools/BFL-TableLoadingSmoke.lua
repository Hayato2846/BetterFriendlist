-- Cold-start and lifecycle regressions. Widgets are mocked; no live taint claims.
local repo = assert(arg[1], "repository root required")
local AddOns = dofile(repo .. "/tools/BFL-SmokeAddOns.lua")
local function Read(path)
	local file = assert(io.open(path, "rb")); local value = file:read("*a"); file:close(); return value
end
local checks = 0
local function Check(value, message) checks = checks + 1; assert(value, message) end
local toc = Read(repo .. "/BetterFriendlist.toc")
local companionToc = Read(repo .. "/BetterFriendlist_DeferredViews/BetterFriendlist_DeferredViews.toc")
local tableToc = Read(repo .. "/BetterFriendlist_TableView/BetterFriendlist_TableView.toc")
local settingsToc = Read(repo .. "/BetterFriendlist_Settings/BetterFriendlist_Settings.toc")
local function TocPosition(path, manifest)
	return assert((manifest or toc):find(path:gsub("/", "\\"), 1, true), "missing TOC entry: " .. path)
end
Check(tableToc:match("## Dependencies: ([^\r\n]+)") == "BetterFriendlist", "Table depends only on the main addon")
Check(TocPosition("## LoadOnDemand: 1", tableToc), "Table loads through its own on-demand companion")
Check(TocPosition("Data/TableColumns.lua") < TocPosition("BetterFriendlist.lua"), "field catalogs load before core entry points")
Check(TocPosition("Modules/ClassIconPacks.lua") < TocPosition("BetterFriendlist.lua"), "class icon styles load before core entry points")
Check(TocPosition("MainWindow.xml", companionToc) < TocPosition("MainWindowModern.xml", companionToc), "window templates load before their Table rows")
Check(TocPosition("Modules/TableSettings.lua", settingsToc) < TocPosition("Modules/SettingsTabs.lua", settingsToc), "Settings owns the Table editor")
Check(TocPosition("UI/NativeFriendMenu.xml") < TocPosition("BetterFriendlist.xml"), "native Friend Link catch templates load before friend rows")
for _, entry in ipairs({ { "TableView.lua", tableToc }, { "TableSettings.lua", settingsToc } }) do
	local path, manifest = entry[1], entry[2]
	Check(not (toc .. companionToc):find(path, 1, true), path .. " is absent from the core and common window manifests")
	Check(manifest:find(path .. " [AllowLoadGameType mainline]", 1, true), path .. " remains excluded from Classic flavors")
end
Check(toc:find("BetterFriendlist_Modern.xml [AllowLoadGameType mainline]", 1, true), "Modern templates remain excluded from Classic flavors")
local mainXML = Read(repo .. "/BetterFriendlist_DeferredViews/MainWindow.xml")
local sharedXML = Read(repo .. "/BetterFriendlist_Modern.xml")
local modernXML = Read(repo .. "/BetterFriendlist_DeferredViews/MainWindowModern.xml")
for _, name in ipairs({ "BFLWhoColumnHeaderTemplate", "BFLModernSocialCardSurfaceTemplate" }) do
	Check(sharedXML:find('name="' .. name .. '"', 1, true), name .. " is available to the editor before the friends window loads")
end
for child, base in pairs({ BFLTableFriendRowTemplate = "BFLModernFriendCardTemplate", BFLTableRecentAllyRowTemplate = "BetterRecentAlliesEntryTemplate, BFLModernSocialCardSurfaceTemplate" }) do
	local row = modernXML:find('name="' .. child .. '" inherits="' .. base .. '"', 1, true)
	Check(row, child .. " inherits the existing BFL row and Modern surface")
	local parents = sharedXML .. mainXML .. modernXML:sub(1, row - 1)
	for name in base:gmatch("[%w_]+") do Check(parents:find('name="' .. name .. '"', 1, true), name .. " is available before " .. child) end
end
-- Check actual Mainline startup providers in both source trees, including the
-- Settings controls and native hyperlink layer reached indirectly by Table.
local roots = {}
for index = 2, #arg do
	roots[#roots + 1] = arg[index]
	local source = AddOns(arg[index]) .. "/"
	local providers = {
		{ "Blizzard_SharedXML", "Blizzard_SharedXML.toc", "Backdrop.xml", "BackdropTemplate" },
		{ "Blizzard_SharedXML", "Blizzard_SharedXML.toc", "Shared/Scroll/MinimalScrollBar.xml", "MinimalScrollBar" },
		{ "Blizzard_SharedXML", "Blizzard_SharedXML.toc", "Mainline/SharedUIPanelTemplates.xml", "UIPanelButtonTemplate" },
		{ "Blizzard_SharedXML", "Blizzard_SharedXML.toc", "Shared/InputBox/InputBoxTemplates.xml", "InputBoxTemplate" },
		{ "Blizzard_SharedXML", "Blizzard_SharedXML.toc", "Shared/Button/ThreeSliceButtonTemplate.xml", "SharedButtonTemplate" },
		{ "Blizzard_Menu", "Blizzard_Menu.toc", "Mainline/MenuTemplates.xml", "WowStyle1DropdownTemplate" },
		{ "Blizzard_Settings_Shared", "Blizzard_Settings_Shared.toc", "Blizzard_SettingControls.xml", "SettingsCheckboxTemplate" },
		{ "Blizzard_UIPanelTemplates", "Blizzard_UIPanelTemplates_Mainline.toc", "Mainline/UIPanelTemplates.xml", "InlineHyperlinkFrameTemplate" },
	}
	for _, provider in ipairs(providers) do
		local tocPath = source .. provider[1] .. "/" .. provider[2]
		local file = io.open(tocPath, "rb")
		if file then file:close() else tocPath = source .. provider[1] .. "/" .. provider[1] .. ".toc" end
		local manifest = Read(tocPath)
		Check(not manifest:match("##%s*LoadOnDemand:%s*1"), provider[1] .. " is available at startup")
		local xmlPath = provider[3]
		if provider[4] == "SettingsCheckboxTemplate" then
			-- 12.2 splits the checkbox into a separate XML file.
			local files = manifest:gsub("\\", "/")
			if files:find("Parts/Checkbox.xml", 1, true) then xmlPath = "Parts/Checkbox.xml" end
			Check(files:find(xmlPath, 1, true), "Settings checkbox XML is loaded by " .. tocPath)
		end
		local xml = Read(source .. provider[1] .. "/" .. xmlPath)
		Check(xml:find('name="' .. provider[4] .. '"', 1, true), provider[4] .. " is defined in " .. arg[index])
	end
	local menuUtil = "MenuUtil"
	local menuSource = Read(source .. "Blizzard_Menu/" .. menuUtil .. ".lua")
	Check(menuSource:find("function%s+" .. menuUtil .. "%.CreateContextMenu%("), "header menu API exists")
	local menuToc = Read(source .. "Blizzard_Menu/Blizzard_Menu.toc")
	Check(not menuToc:match("##%s*LoadOnDemand:%s*1"), "header menus do not require a social addon to load")
	local buttonAPI = Read(source .. "Blizzard_APIDocumentationGenerated/SimpleButtonAPIDocumentation.lua")
	local normalTextureAPI = assert(buttonAPI:match('Name = "SetNormalTexture"(.-)Name = "SetPushedAtlas"'))
	Check(normalTextureAPI:find('{ Name = "asset", Type = "TextureAsset", Nilable = false }', 1, true), "normal textures require a valid asset in " .. arg[index])
end
local modules, saved, active, timers = {}, {}, false, {}
local BFL = { L = {}, IsRetail = true, IsMainline = true, HasModernScrollBox = true, HasRecentAllies = true }
function BFL:RegisterModule(name, module) modules[name] = module; return module end
function BFL:GetModule(name) return modules[name] end
function BFL:RegisterLocale() end
function BFL:IsSecret() return false end
local env = setmetatable({ BFL = BFL, BFL_LOCALE_ENUS = BFL.L, unpack = table.unpack,
	FRIENDS_LIST_ONLINE = "Online", FRIENDS_LIST_OFFLINE = "Offline", MAGE = "Mage",
	ADD = "Add", EDIT = "Edit", DELETE = "Delete", RESET = "Reset", APPLY = "Apply", CANCEL = "Cancel",
	C_FriendList = {}, C_BattleNet = {}, C_PartyInfo = {}, SlashCmdList = {},
}, { __index = _G })
env._G = env
local function Load(path) return assert(load(Read(repo .. "/" .. path), "@" .. path, "t", env))("BetterFriendlist", BFL) end
Load("Utils/ClassicCompat.lua")
env.CopyTable = function(value)
	local result = {}; for key, child in pairs(value) do result[key] = type(child) == "table" and env.CopyTable(child) or child end; return result
end
env.C_Timer = { NewTimer = function(_, callback)
	local timer = { callback = callback, Cancel = function(self) self.cancelled = true end }; timers[#timers + 1] = timer; return timer
end }
modules.DB = { Get = function(_, key, fallback) if key == nil then return saved end; if saved[key] == nil then return fallback end; return saved[key] end,
	Set = function(_, key, value) saved[key] = value end, GetNickname = function() end }
modules.FriendsUI = { IsTableActive = function() return active end, IsModernActive = function() return true end,
	IsTableStyleSelectable = function() return true end, StyleModernWhoHeader = function(_, header) header:SetHeight(24) end,
	GetModernThemeColors = function() return { accent = { 1, 0.82, 0 }, disabledText = { 0.5, 0.5, 0.5 } }, false end,
	StyleFriendCard = function() end, GetModernScrollBoxRightInset = function() return 18 end, GetModernScrollBarGap = function() return 7 end }
modules.FriendsList = { GetDisplayName = function(_, friend) return friend.name end, ResumeDeferredRosterRefresh = function() return false end,
	GetFriendUID = function(_, friend) return friend.uid end,
	SetButtonSelectionVisual = function(_, row, selected) row.selected, row.bflSelected = selected, selected end }

-- Only startup templates are permitted. No Blizzard social/Who LoD addon is loaded.
local templates = { BFLWhoColumnHeaderTemplate = true, SharedButtonTemplate = true, MinimalScrollBar = true, BFLModernSocialCardSurfaceTemplate = true }
for _, path in ipairs({ "BetterFriendlist_TableView/TableView.lua", "BetterFriendlist_Settings/Modules/TableSettings.lua" }) do
	for call in Read(repo .. "/" .. path):gmatch("CreateFrame%b()") do
		local template = call:match(',%s*"([^"]+)"%)$')
		if template then Check(templates[template], path .. " has a startup-safe template provider for " .. template) end
	end
end
local Node = {}; Node.__index = Node
local function New(parent, kind) return setmetatable({ kind = kind or "Frame", width = parent and parent.width or 640, height = 24, scripts = {}, shown = true, parent = parent }, Node) end
function Node:GetWidth()
	if self.kind == "FontString" and self.width == 0 then
		local _, size = self:GetFont()
		return #(self.text or "") * size / 2
	end
	return self.width
end
function Node:GetHeight() return self.height end
function Node:GetSize() return self.width, self.height end
function Node:GetFrameLevel() return self.frameLevel or 5 end
function Node:SetFrameLevel(level) self.frameLevel = level end
function Node:GetFont() return self.fontPath or "TestFont", self.fontSize or 12, self.fontFlags or "" end
function Node:SetFontObject()
	self.fontPath, self.fontSize, self.fontFlags = nil, nil, nil
end
function Node:SetFont(path, size, flags)
	self.fontPath, self.fontSize, self.fontFlags = path, size, flags
	return true
end
function Node:GetJustifyH() return self.justifyH or "CENTER" end
function Node:GetStringHeight()
	local _, size = self:GetFont()
	return self.wordWrap and math.max(1, math.ceil(#(self.text or "") * size / 2 / math.max(1, self.width))) * size or size
end
function Node:GetEffectiveScale() return 1 end
function Node:GetLeft() return 0 end
function Node:GetCenter() return self.width / 2, self.height / 2 end
function Node:GetFontString() self.fontString = self.fontString or New(self, "FontString"); return self.fontString end
function Node:GetStringWidth() return 40 end
function Node:GetUnboundedStringWidth() return 40 end
function Node:GetWrappedWidth() return self.wrappedWidth or 40 end
function Node:GetLineHeight() return 14 end
function Node:CalculateScreenAreaFromCharacterSpan(first, last)
	assert(first == 1 and last == #self.text + 1, "the selected span includes the entire rendered name")
	return self.lineAreas
end
function Node:IsEnabled() return self.enabled ~= false end
function Node:SetNormalTexture(texture)
	assert(texture ~= nil, "SetNormalTexture requires a non-nil TextureAsset")
	self.normalSlot = texture
end
function Node:SetHighlightTexture(texture) self.highlightSlot = texture end
function Node:GetNormalTexture() return self.normalSlot end
function Node:GetHighlightTexture() return self.highlightSlot end
function Node:GetPushedTexture() return self.pushedSlot end
function Node:GetDisabledTexture() return self.disabledSlot end
function Node:SetWidth(value) self.width = value end
function Node:SetHeight(value) self.height = value end
function Node:SetSize(width, height) self.width, self.height = width, height end
function Node:SetScript(script, handler) self.scripts[script] = handler end
function Node:GetScript(script) return self.scripts[script] end
function Node:HookScript(script, handler)
	local original = self.scripts[script]
	self.scripts[script] = function(...) if original then original(...) end; handler(...) end
end
function Node:SetParent(parent) self.parent = parent end
function Node:GetParent() return self.parent end
function Node:DoesClipChildren() return self.clipsChildren == true end
function Node:Show() self.shown = true end
function Node:Hide() local wasShown = self.shown; self.shown = false; if wasShown and self.scripts.OnHide then self.scripts.OnHide(self) end end
function Node:SetShown(shown) if shown then self:Show() else self:Hide() end end
function Node:IsShown() return self.shown end
function Node:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Node:CreateTexture() return New(self, "Texture") end
function Node:CreateFontString() return New(self, "FontString") end
function Node:SetThumbTexture() self.thumb = New(self) end
function Node:GetThumbTexture() return self.thumb end
function Node:SetValue(value) self.value = value; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end end
function Node:RegisterCallback(event, handler) self.callbacks = self.callbacks or {}; self.callbacks[event] = handler end
function Node:SetScrollPercentage(value) self.percentage = value; if self.callbacks and self.callbacks.OnScroll then self.callbacks.OnScroll(self, value) end end
function Node:GetAtlas() return "test-atlas" end
function Node:SetDesaturated() end
function Node:SetVertexColor() end
Node.SetAtlas = function(self, atlas) self.atlas = atlas end
BFL.HasAtlas = function(atlas) return atlas == "classicon-MAGE" end
BFL.SetTextureOrAtlas = function(texture, atlas, _, _, options)
	if BFL.HasAtlas(atlas) then
		texture.atlas = atlas
		if options and options.resetTexCoords then texture:SetTexCoord(0, 1, 0, 1) end
		return true
	end
	texture:SetTexture(atlas)
end
for _, method in ipairs({ "SetPoint", "SetAllPoints", "ClearAllPoints", "SetClipsChildren", "SetColorTexture", "SetJustifyH", "SetJustifyV", "SetWordWrap", "SetMaxLines", "SetText", "SetTextColor", "EnableMouse", "RegisterForClicks", "RegisterForDrag", "SetEnabled", "SetMaxLetters", "SetHorizontal", "SetRotation", "SetTexCoord", "SetTexture", "SetPanExtentPercentage", "SetAlpha", "SetFrameStrata", "SetNormalFontObject", "SetHighlightFontObject", "SetDisabledFontObject" }) do Node[method] = function() end end
function Node:SetVisibleExtentPercentage(value)
	self.visibleExtentPercentage = value
	self.Track.Thumb:SetShown(self:HasScrollableExtent())
end
function Node:HasScrollableExtent()
	local extent = self.visibleExtentPercentage or 0
	return extent > 0.000001 and extent < 1 - 0.000001
end
function Node:SetTexCoord(...) self.uv = { ... } end
function Node:SetColorTexture(...) self.color = { ... } end
function Node:SetPoint(...) self.point = { ... } end
function Node:SetHitRectInsets(...) self.insets = { ... } end
function Node:SetAlpha(alpha) self.alpha = alpha end
function Node:GetAlpha() return self.alpha or 1 end
function Node:SetEnabled(enabled) self.enabled = enabled end
function Node:Click() self.scripts.OnClick(self) end
function Node:SetText(text) self.text = text end
function Node:GetText() return self.text end
function Node:HighlightText() end
function Node:SetFocus() self.focused = true end
function Node:SetText(text) self.text = tostring(text or "") end
function Node:SetTexture(texture) self.texture = texture end
function Node:SetWordWrap(wrap) self.wordWrap = wrap end
function Node:SetNonSpaceWrap(wrap) self.nonSpaceWrap = wrap end
function Node:SetMaxLines(lines) self.maxLines = lines end
function Node:SetJustifyH(justify) self.justifyH = justify end
BFL.GetAtlasInfo = function(atlas)
	if not atlas then return end
	return { file = "test-atlas-file", width = 17, height = 11, leftTexCoord = .1, rightTexCoord = .2, topTexCoord = .3, bottomTexCoord = .5 }
end
env.hooksecurefunc = function() end
local frames = {}
env.CreateFrame = function(kind, _, parent, template)
	assert(not template or templates[template], "unavailable inherited template: " .. tostring(template))
	local node = New(parent, kind); node.template = template; frames[#frames + 1] = node; return node
end
local create = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
	local node = create(kind, name, parent, template)
	if template == "MinimalScrollBar" then
		node.Back, node.Forward, node.Track = New(node, "Button"), New(node, "Button"), New(node)
		node.Back.Texture, node.Forward.Texture = New(node.Back, "Texture"), New(node.Forward, "Texture")
		node.Back.GetAtlas, node.Forward.GetAtlas = function() return "back" end, function() return "forward" end
		for _, arrow in ipairs({ node.Back, node.Forward }) do
			function arrow:SetDisplacedRegions(x, y, texture)
				assert(x == 1 and y == 1 and texture == self.Texture)
			end
		end
		node.Track.Thumb = New(node.Track, "Button")
		node.Track.Thumb.GetAtlas = function() return "middle", "begin", "end" end
		for _, owner in ipairs({ node.Track, node.Track.Thumb }) do owner.Begin, owner.Middle, owner.End = New(owner, "Texture"), New(owner, "Texture"), New(owner, "Texture") end
	end
	return node
end
local components = {}
function components:CreateDropdown(parent, _, entries, selected, choose)
	for index, value in ipairs(entries.values) do assert(entries.labels[index]); selected(value) end
	local row = New(parent)
	row.choose = choose
	return row
end
function components:CreateCheckbox(parent, _, value)
	local row = New(parent)
	row.checkBox, row.Label = New(row, "CheckButton"), New(row, "FontString")
	row.value = value
	function row:GetValue() return self.value end
	function row:SetValue(checked) self.value = checked end
	return row
end
function components:CreateInput(parent, _, value)
	local row = New(parent)
	row.Input = New(row, "EditBox")
	function row:SetValue(text) self.Input:SetText(text) end
	row:SetValue(value)
	return row
end
function components:CreateButton(parent) return New(parent, "Button") end
function components:CreateHeader(parent) return New(parent) end
function components:CreateLabel(parent) return New(parent) end
function components:CreateColorPicker(parent, _, color, _, options)
	local row = New(parent)
	row.currentColor, row.options = color, options
	function row:SetColor(r, g, b, a)
		self.currentColor = r and { r = r, g = g, b = b, a = a } or nil
	end
	return row
end
modules.Settings = { internals = { CreateFontFlagsDropdown = function(parent, db, key, refresh)
	local row = New(parent)
	function row:RefreshFontFlagSelection() self.flags = db:Get(key) end
	function row:ChooseFlags(flags) db:Set(key, flags); refresh() end
	return row
end } }
env.STANDARD_TEXT_FONT = "TestFont"
BFL.FontManager = {
	ApplyFont = function(_, text, path, size, flags) text:SetFont(path, size, flags) end,
	RefreshWindowFonts = function() end,
	GetFontNames = function() return { "Other Font" } end,
	ResolveFontPath = function(_, name, fallback) return name == "Other Font" and "Other.ttf" or fallback end,
	NormalizeFontFlags = function(_, flags) return flags == "OUTLINE" and flags or "" end,
}
BFL.SettingsComponents = components
assert(#roots == 2, "Table API validation requires Retail and Forever source roots")
local contracts = assert(loadfile(repo .. "/tools/BFL-TableWidgetContracts.lua"))()(roots, AddOns)
do
	local texture = { kind = "Texture" }
	contracts:Validate(texture, "SetTexture", 134400)
	contracts:Validate(texture, "SetTexture", "Interface/Icons/INV_Misc_QuestionMark")
	contracts:Validate(texture, "SetTexture", nil)
	Check(not pcall(contracts.Validate, contracts, texture, "SetTexture", texture), "A texture widget is not a file asset")
	Check(not pcall(contracts.Validate, contracts, texture, "SetTexture", false), "A boolean is not a file asset")
end
local contractErrors = {}
for name, method in pairs(Node) do
	if type(method) == "function" then Node[name] = function(widget, ...)
		local ok, reason = pcall(contracts.Validate, contracts, widget, name, ...)
		if not ok then contractErrors[#contractErrors + 1] = reason; error(reason, 0) end
		return method(widget, ...)
	end end
end
env.GetClassAtlas = function(classFile) return "classicon-" .. classFile end
Load("Locales/enUS.lua"); Load("Utils/ClassUtils.lua"); Load("Data/TableColumns.lua")
Load("Modules/ClassIconPacks.lua"); Load("BetterFriendlist_TableView/TableView.lua"); Load("BetterFriendlist_Settings/Modules/TableSettings.lua"); Load("Modules/RecentAllies.lua")
local model, editor, recent = modules.TableView, modules.TableSettings, modules.RecentAllies
env.GetServerTime = function() return 100000 end
env.SecondsToTime = function(seconds) assert(type(seconds) == "number" and seconds >= 0); return tostring(seconds) end

do
	local sample = model:PreviewRecords("recent_allies")[1]
	local context = model:Context("recent_allies", sample)
	Check(context.name == sample.characterData.name and context.interaction == sample.interactionData.interactions[1].description,
		"the Table editor can preview Recent Allies before Interactions loads")
end
assert(load(Read(repo .. "/BetterFriendlist_Interactions/Modules/RecentAlliesView.lua"), "@RecentAlliesView.lua", "t", env))("BetterFriendlist_Interactions", { BFL = BFL })

do
	local savedLayouts = saved.tableLayouts
	local function MakeAlly(name, time)
		return assert(recent:NormalizeAlly({ characterData = { name = name },
			stateData = {}, interactionData = { interactions = { { description = "Activity", timestamp = time } } } }))
	end
	local latest, earlier = MakeAlly("Latest", 200), MakeAlly("Earlier", 100)
	local allies = { latest, earlier }
	local normalize, formatInteraction = recent.NormalizeAlly, recent.GetInteractionText
	recent.NormalizeAlly = function() error("the sort rebuilt an already normalized Recent Ally") end
	recent.GetInteractionText = function() error("the timestamp sort formatted the interaction label") end
	active = true
	model:SaveLayout("recent_allies", { columns = { { id = "interactiontime", visible = true } },
		sort = { id = "interactiontime" } })
	model:Sort("recent_allies", allies, nil, true)
	Check(allies[1] == earlier and allies[2] == latest, "Recent Allies sort normalized timestamps without recomputing activity history")
	recent.NormalizeAlly, recent.GetInteractionText = normalize, formatInteraction
	saved.tableLayouts, active = savedLayouts, false
end

-- Core initializes modules with pairs(), so another module can open Settings first.
Check(model.editorView == "friends" and type(model.drafts) == "table", "Table state is usable before module Initialize")
env.UIParent = New()
saved.tableLayouts = { friends = { columns = { { id = "custom:9000", title = "Cold", format = string.rep("long text ", 10), visible = true, wrap = true, width = 90 } } } }
local coldPreview = model:RenderPreview(New())
Check(model.measureText ~= nil, "saved wrapped columns can measure a preview before module initialization")
coldPreview:Release()
saved.tableLayouts, model.editorID = nil, nil
model:Draft().title = "unsaved"
model:Initialize()
Check(model:Draft().title == "unsaved", "late Initialize preserves an existing editor draft")
local parent = New()
local hiddenCount = #frames
editor:Build(parent, {}, function() end)
Check(#frames == hiddenCount, "Table settings are not built under Modern")
active = true
editor:Build(parent, {}, function() end)
local firstPreview
for _, frame in ipairs(frames) do if frame:GetScript("OnSizeChanged") then firstPreview = frame end end
Check(firstPreview ~= nil, "Settings preview has a responsive layout callback")
model.editorView, model.editorID = "recent_allies", nil
editor:Build(parent, {}, function() end)
Check(firstPreview:GetScript("OnSizeChanged") == nil and firstPreview.parent == nil, "rebuilding Settings releases the previous preview and its callback")
Check(active, "Table settings retain their active interface style")
model.editorView, model.editorID = "friends", "name"
editor:Build(parent, {}, function() end)
local stableFrames = #frames
for i = 1, 50 do
	model.editorView, model.editorID = i % 2 == 0 and "friends" or "recent_allies", nil
	editor:Build(parent, {}, function() end)
end
Check(#frames == stableFrames, "switching Table editor views reuses controls and preview frames")
Check(firstPreview:GetScript("OnSizeChanged") ~= nil and firstPreview.parent ~= nil,
	"restoring the first preview rebinds its sizing callback")
model.editorView, model.editorID = "friends", "tags"
editor:Build(parent, {}, function() end)
local tagsLayout = editor.focusRows["table.tagsWrap"]
local autoWidth = editor.focusRows["table.autoWidth"]
Check(autoWidth and autoWidth.BFL_SettingHelpKey == "TABLE_AUTO_WIDTH", "automatic width exposes contextual settings help")
Check(tagsLayout and tagsLayout.BFL_SettingHelpKey == "TABLE_TAG_LAYOUT" and not editor.focusRows["table.wrap"],
	"Friend Tags have their own layout control in place of Column text")
tagsLayout.choose("wrap")
Check(model:Draft().wrap and not model:FindColumn("friends", "tags").wrap and model:ApplyDraft(),
	"Tag layout previews a draft and applies the wrapped column to the roster")
Check(model:FindColumn("friends", "tags").wrap, "Tag layout persists through the current column format")
model:SetWrap("friends", "tags", false)
for _, view in ipairs({ "friends", "recent_allies" }) do
	model.editorView, model.editorID = view, nil
	model:CreateColumn()
	model:Draft().title, model:Draft().format = "Details", "%name% - %level%"
	editor:Build(parent, {}, function() end)
	Check(editor.focusRows["table.format"] and editor.preview, view .. " renders custom column controls and its draft preview")
end
active = true
for _, view in ipairs({ "friends", "recent_allies" }) do
	local owner = New()
	local outer, scrollBox, scrollBar = New(owner), New(), New()
	outer.clipsChildren = view == "friends"
	local host = model:Configure(outer, view, scrollBox, scrollBar)
	if view == "friends" then
		local priorLayout = model:GetLayout(view)
		local autoFit = model:DefaultLayout(view)
		for _, column in ipairs(autoFit.columns) do
			if column.id == "game" or column.id == "realm" or column.id == "faction" then column.visible = true end
		end
		local normalWidth = scrollBox:GetWidth()
		scrollBox:SetWidth(762)
		model:SaveLayout(view, autoFit)
		local _, total = model:Geometry(view, 726)
		Check(total > 726 and total - 726 < 1e-8, "auto-fit arithmetic reproduces positive rounding overflow")
		Check(host.maxOffset == 0 and not host.slider:IsShown() and not host.slider.Track.Thumb:IsShown(),
			"rounding overflow does not show a track without a thumb")
		scrollBox:SetWidth(343)
		local normalize, position = model.NormalizeLayout, model.PositionCells
		local normalized, positioned = 0, 0
		model.NormalizeLayout = function(self, ...)
			normalized = normalized + 1
			return normalize(self, ...)
		end
		model.PositionCells = function(self, ...)
			positioned = positioned + 1
			return position(self, ...)
		end
		model:LayoutHost(host, "name", 170)
		Check(normalized == 0 and positioned == 1,
			("a resize reuses the normalized layout and positions once, got %d layout reads and %d passes"):format(normalized, positioned))
		local overflow = host.maxOffset
		Check(overflow > 30 and host.slider:IsShown() and host.slider.Track.Thumb:IsShown(), "real overflow shows a scrollable bar")
		Check(scrollBox.point[1] == "BOTTOMRIGHT" and scrollBox.point[5] == 20, "visible horizontal scrollbar reserves viewport space")
		normalized, positioned = 0, 0
		host.slider:SetScrollPercentage(.65)
		Check(math.abs(host.offset - .65 * overflow) < .001, "native scrollbar progress advances the column offset")
		Check(normalized == 0 and positioned == 1, "scrolling outside layout still repositions cells without rereading the layout")
		model.NormalizeLayout, model.PositionCells = normalize, position
		scrollBox:SetWidth(762)
		model:LayoutHost(host)
		Check(host.offset == 0 and not host.slider:IsShown(), "auto-fit clears prior progress and hides the bar")
		Check(scrollBox.point[1] == "BOTTOMRIGHT" and scrollBox.point[5] == 0, "hidden horizontal scrollbar returns its space to the viewport")
		model:SaveLayout(view, { columns = {
			{ id = "name", visible = true },
			{ id = "accountdetails", visible = true, width = 50 },
		} })
		Check(host.headers[2].text == "+N" and host.headers[2]:GetWidth() == 50
			and model:Title(host.headers[2].column) == BFL.L.FILTER_BUILDER_FIELD_MULTI_ACCOUNT,
			"the narrow header shows +N while the full title remains available for tooltips and Settings")
		model:ToggleSort(view, "accountdetails")
		Check(host.headers[2].text == "+N ^", "sorting keeps the abbreviated title and direction marker")
		local sampleHeader = model:RenderSettingsSampleHeader(New(), 640)
		Check(sampleHeader.headers[2].text == "+N", "passive previews show the same compact header")
		scrollBox:SetWidth(normalWidth)
		model:SaveLayout(view, priorLayout)
	end
	Check(host and #host.headers > 0 and host.header:IsShown(), view .. " creates its full header host without social templates")
	Check(host.slider:GetParent() == (outer.clipsChildren and owner or outer), view .. " keeps the scrollbar outside the clipped roster")
	host.maxOffset = 120
	host.header:Hide()
	Check(not host.slider:IsShown(), view .. " hides the scrollbar when the tab closes")
	host.header:Show()
	host.header:GetScript("OnShow")(host.header)
	Check(host.slider:IsShown(), view .. " restores the scrollbar on the tab with overflow")
	local back = host.slider.Back.Texture
	Check(back.texture == "test-atlas-file" and table.concat(back.uv, ",") == "0.2,0.3,0.1,0.3,0.2,0.5,0.1,0.5",
		view .. " rotates the exact atlas region after selecting its backing file")
	Check(back:GetWidth() == 11 and back:GetHeight() == 17, view .. " swaps the atlas dimensions at native scale")
	local thumb = host.slider.Track.Thumb
	thumb:SetWidth(5.5)
	thumb:GetScript("OnSizeChanged")(thumb)
	Check(math.abs(thumb.Middle.uv[6] - .4) < .001, view .. " crops the native thumb center along the rotated axis")
	Check(model:Configure(outer, view, scrollBox, scrollBar) == host, view .. " reuses the existing header host")
	if view == "friends" then
		outer.ScrollBox = scrollBox
		env.BetterFriendsFrame = { ScrollFrame = outer, MinimalScrollBar = scrollBar }
		local linkCalls = 0
		local source = Read(repo .. "/Modules/FriendsList.lua")
		local first = assert(source:find("function FriendsList:BindFriendGroupAction(", 1, true))
		local last = assert(source:find("function FriendsList:UpdateFriendButton(", first, true))
		Load("Utils/FriendNotes.lua")
		Load("Utils/FriendActions.lua")
		assert(load("local BFL, FriendsList = ...\n" .. source:sub(first, last - 1), "@bind friend row actions", "t", env))(BFL, modules.FriendsList)
		modules.NativeFriendMenu = { UpdateRow = function(_, _, row)
			Check(row.bflGroupActionUID == "wow_Aster" and row.bflFriendAction.name == "Aster",
				"Table binds the rendered contact before the native menu sees the row")
			linkCalls = linkCalls + 1
		end }
		local row = New()
		local friend = { uid = "wow_Aster", name = "Aster", connected = true, type = "wow" }
		local data = { friend = friend }
		local layoutRow, normalize, style = model.LayoutRow, model.NormalizeLayout, modules.FriendsUI.StyleFriendCard
		local normalizations, passes = 0, 0
		model.NormalizeLayout = function(self, ...)
			normalizations = normalizations + 1
			return normalize(self, ...)
		end
		model.LayoutRow = function(self, target, ...)
			Check(target.styled, "Table applies cell geometry after styling the friend card")
			passes = passes + 1
			return layoutRow(self, target, ...)
		end
		modules.FriendsUI.StyleFriendCard = function(_, target) target.styled = true end
		modules.FriendsList.GetTableNameText = function(_, _, separateCharacter)
			return separateCharacter and "Account only" or "Account and character"
		end

		local oldLayout = env.CopyTable(saved.tableLayouts)
		-- A profile change replaces the saved layout, invalidating the render snapshot.
		local updatedLayout = env.CopyTable(saved.tableLayouts)
		updatedLayout.friends = { columns = { { id = "name" }, { id = "character" } } }
		modules.DB:Set("tableLayouts", updatedLayout)
		model:UpdateFriendRow(modules.FriendsList, row, data)
		model:UpdateFriendRow(modules.FriendsList, New(), data)
		Check(linkCalls == 2 and #row.tableCells > 0, "Table friend rows retain the native Friend Link adapter")
		Check(passes == 2 and normalizations == 1, "two friend rows share one normalized layout and one geometry pass each")
		Check(row.tableContext.name == "Account only", "a replaced layout takes effect for the next row render")

		local friends = modules.FriendsList
		local scrollBox = friends.scrollBox
		friends.scrollBox = host.scrollBox
		Check(model:ReuseFriendRow(friends, row, data) and passes == 2 and linkCalls == 3,
			"an unchanged row keeps its cells and retains native link routing on reopening")
		Check(not model:ReuseFriendRow(friends, row, { friend = data.friend }),
			"a recycled row cannot reuse another element's render")
		friends.selectedFriend = data.friend
		Check(not model:ReuseFriendRow(friends, row, data), "a changed selection refreshes the affected row")
		friends.selectedFriend = nil
		local shownWidth = row:GetWidth()
		row:SetWidth(shownWidth - 12)
		Check(not model:ReuseFriendRow(friends, row, data), "a changed row width invalidates its current layout")
		row:SetWidth(shownWidth)
		local beforeVersion = BFL.FriendsListVersion
		BFL.FriendsListVersion = (beforeVersion or 0) + 1
		Check(not model:ReuseFriendRow(friends, row, data), "pooled friend records from a new roster cannot match by reference")
		BFL.FriendsListVersion = beforeVersion
		row.travelPassButton = New(row, "Button")
		row.bflFriendCardInGroup = false
		modules.FriendsUI.GetFriendCardGroupState = function() return true end
		Check(not model:ReuseFriendRow(friends, row, data), "a changed live party icon refreshes its row")
		row.travelPassButton, modules.FriendsUI.GetFriendCardGroupState = nil, nil
		friends.scrollBox = scrollBox

		local ownRow = New(nil, "Button")
		ownRow.bflSelfRow = true
		local ownData = { friend = { type = "bnet", bflSelf = true, connected = true, characterName = "Liora",
			areaName = "Stormwind", className = "Mage", level = 42 } }
		model:UpdateFriendRow(friends, ownRow, ownData)
		Check(ownRow.tableContext.character == "Liora" and ownRow.tableContext.zone == "Stormwind"
			and ownRow.tableContext.level ~= "", "Self paints the character, zone and level through normal Table cells")
		Check(linkCalls == 3 and not ownRow.friendData and not ownRow.bflFriendAction and not ownRow.tableHoverWatcher,
			"Self skips native menus, action binding and cell tooltips")
		local nameColumn = model:FindReadColumn("friends", "name")
		local wasVisible = nameColumn.visible
		nameColumn.visible = false
		model:UpdateFriendRow(friends, ownRow, ownData)
		Check(ownRow.tableContext.character == "Liora", "A lone Character column uses the regular character text")
		nameColumn.visible = wasVisible

		host.reopening = true
		model:LayoutHost(host)
		local stablePasses = passes
		model:LayoutHost(host)
		Check(passes == stablePasses and not host.layingOut, "a stable Table reopening skips positioning the existing cells")
		host.scrollBox:SetWidth(host.scrollBox:GetWidth() - 14)
		model:LayoutHost(host)
		Check(passes > stablePasses, "a new viewport width still repositions the Table cells")
		host.scrollBox:SetWidth(host.scrollBox:GetWidth() + 14)
		host.reopening = nil
		model.LayoutRow, model.NormalizeLayout, modules.FriendsUI.StyleFriendCard = layoutRow, normalize, style
		modules.FriendsList.GetTableNameText = nil
		modules.DB:Set("tableLayouts", oldLayout)
	end
	active = false
	model:OnStyleChanged()
	Check(not host.header:IsShown() and not host.slider:IsShown(), view .. " hides Table controls on style exit")
	active = true
end
active = false

-- Exercise the real BFL binding guard, not a mock that replaces every view.
local compat = Read(repo .. "/Utils/ClassicCompat.lua")
local start = assert(compat:find("local scrollBoxRegistrations", 1, true))
local finish = assert(compat:find("-- Create button pool for Classic scroll frames", start, true))
BFL.InitScrollBoxListWithScrollBar = assert(load("local BFL = ...; local Compat = {};\n" .. compat:sub(start, finish - 1) .. "\nreturn Compat.InitScrollBoxListWithScrollBar", "@scroll binding guard", "t", env))(BFL)
local bindings = 0
env.ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, _, view) bindings = bindings + 1; box:SetView(view) end }
env.CreateScrollBoxListLinearView = function()
	return { SetElementFactory = function(self, callback) self.factory = callback end,
		SetElementResetter = function(self, callback) self.resetter = callback end,
		SetElementExtentCalculator = function(self, callback) self.extent = callback end }
end
local box, bar = New(), New()
function box:SetView(view) self.view = view end
local recentFrame = New(); recentFrame.ScrollBox, recentFrame.ScrollBar = box, bar
recent:OnLoad(recentFrame)
Check(box.view == recent.view and bindings == 1, "Recent Allies binds its initial view exactly once")
active = true
recent:OnLoad(recentFrame)
Check(box.view == recent.view and bindings == 1, "Table transition installs the new Recent Allies view without rebinding")
local chosen
box.view.factory(function(template) chosen = template end, {})
Check(chosen == "BFLTableRecentAllyRowTemplate" and box.view.extent(nil, {}) == model:RowHeight(), "Table Recent Allies uses its own row template and extent")
active = false
recent:OnLoad(recentFrame)
box.view.factory(function(template) chosen = template end, {})
Check(box.view == recent.view and bindings == 1 and chosen == "BetterRecentAlliesEntryTemplate" and box.view.extent(nil, {}) == 53, "leaving Table restores the ordinary Recent Allies view")
-- The existing initializer writes its compatibility texture on every recycle.
-- Table must keep that normal slot invisible and bind Modern's highlight.
active = true
env.BetterFriendsFrame.RecentAlliesFrame = recentFrame
env.BetterFriendsFrame.IsShown = function() return true end
recentFrame:Show()
local allyRow = New(nil, "Button")
for _, key in ipairs({ "CharacterData", "OnlineStatusIcon", "StateIconContainer", "PartyButton", "NormalTexture", "HighlightTexture", "highlight" }) do
	local texture = key:find("Texture") or key == "highlight" or key == "OnlineStatusIcon"
	allyRow[key] = New(allyRow, key == "PartyButton" and "Button" or texture and "Texture" or "Frame")
end
allyRow.PartyButton.ActionIcon = New(allyRow.PartyButton, "Texture")
allyRow.normalSlot = allyRow.NormalTexture
local initializeEntry = recent.InitializeEntry
recent.InitializeEntry = function(_, row, data)
	row.elementData = data
	row.NormalTexture:SetColorTexture(1, 1, 0, 1); row.NormalTexture:SetAlpha(1); row.NormalTexture:Show()
end
local ally = { characterData = { name = "Asteria", fullName = "Asteria-Home", classID = 8 }, stateData = { isOnline = true }, interactionData = { interactions = {} } }
model:UpdateRecentRow(recent, allyRow, ally)
Check(allyRow:GetNormalTexture() == allyRow.NormalTexture and not allyRow.NormalTexture:IsShown(), "Recent Allies keeps its valid normal slot without displaying the Legacy surface")
allyRow:GetNormalTexture():Show()
Check(allyRow:GetNormalTexture():GetAlpha() == 0, "native button states cannot reveal the compatibility texture when they re-show it")
Check(allyRow:GetHighlightTexture() == allyRow.highlight and allyRow.selected == false, "Recent Allies binds its Modern highlight with an explicit unselected state")
recentFrame.selectedEntry = allyRow
model:UpdateRecentRow(recent, allyRow, ally)
Check(allyRow.selected == true and allyRow:GetNormalTexture() == allyRow.NormalTexture and allyRow.NormalTexture:GetAlpha() == 0 and not allyRow.NormalTexture:IsShown(), "recycling preserves the current Recent Allies selection and invisible normal slot")
recent.view.resetter(allyRow)
Check(allyRow.elementData == nil and allyRow.friendData == nil and allyRow.tableRecord == nil
	and allyRow.tableContext == nil, "recycled Recent Allies rows release their data in Table style")
recent.InitializeEntry, recentFrame.selectedEntry = initializeEntry, nil
do
	local source = Read(repo .. "/BetterFriendlist.lua"):gsub("\r\n", "\n")
	local method = assert(source:match("(function BFL:SetSocialListMessage.-\nend)"))
	assert(load("local BFL = ...;\n" .. method, "@social list state", "t", env))(BFL)
	BFL:SetSocialListMessage(recentFrame, "Loading")
	Check(recentFrame.BFL_ListMessage:IsShown() and not recentFrame.BFL_ListMessage.reset, "passive state has no reset action")
end
local lastView = recent.view
BFL.HasRecentAllies, active = false, true
recentFrame.LoadingSpinner = New()
recent:Refresh(recentFrame)
Check(not recentFrame.BFL_ListMessage:IsShown(), "unsupported client drops stale messages")
Check(recent.view == lastView and recentFrame.UnavailableText and not recentFrame.LoadingSpinner:IsShown(), "unavailable Recent Allies does not reinitialize a scroll view")

-- Exercise the callbacks that a cold frame construction alone cannot reach.
env.UIParent = New()
local cursorX, cursorY, leftDown = 100, 12, true
env.GetCursorPosition = function() return cursorX, cursorY end
env.IsMouseButtonDown = function(button) assert(button == "LeftButton"); return leftDown end
env.ScrollBoxConstants = { RetainScrollPosition = true, UpdateImmediately = true }
local tooltipLines = 0
env.GameTooltip = {
	SetOwner = function(_, owner, anchor) assert(owner.kind and anchor == "ANCHOR_RIGHT") end,
	SetText = function(_, text) assert(type(text) == "string") end,
	AddLine = function(_, text) assert(type(text) == "string"); tooltipLines = tooltipLines + 1 end,
	Show = function() end, Hide = function() end,
}
env.BFL_Tooltip, env.GameTooltip_Hide = env.GameTooltip, env.GameTooltip.Hide
env.StaticPopupDialogs, env.YES, env.NO = {}, "Yes", "No"
local popup
env.StaticPopup_Show = function(which, text1, text2, data)
	assert(type(which) == "string" and text1 == nil and text2 == nil and type(data.view) == "string")
	popup = { dialog = env.StaticPopupDialogs[which], data = data }
end
BFL.ShowInputDialog = env.StaticPopup_Show
local menuItems, menuActions, scopes
BFL.CreateContextMenu = function(owner, generator)
	assert(owner.kind == "Button" and type(generator) == "function")
	menuItems, menuActions, scopes = {}, {}, {}
	local root = {
		CreateTitle = function(_, text) scopes[#scopes + 1] = text end,
		CreateButton = function(self, text, callback)
			assert(type(text) == "string")
			if not callback then
				return { CreateButton = function(_, label, action)
					assert(type(label) == "string" and type(action) == "function")
				end }
			end
			assert(type(callback) == "function")
			menuActions[text] = callback
			menuItems[#menuItems + 1] = callback
		end,
		CreateDivider = function() end,
		CreateCheckbox = function(_, text, selected, callback)
			assert(type(text) == "string" and type(selected()) == "boolean" and type(callback) == "function")
			menuActions[text] = callback
			menuItems[#menuItems + 1] = callback
		end,
	}
	generator(owner, root)
end
modules.Settings.ShowLegacyReview = function() end
modules.LegacySettingsReview = { Navigate = function(_, route) assert(route == "table") end, QueueSample = function() end }
modules.FriendsUI.GetModernThemeColors = function()
	return { accent = { 0.3, 0.7, 1 }, disabledText = { 0.5, 0.5, 0.5 }, control = { 0.04, 0.06, 0.1 }, text = { 0.9, 0.9, 0.9, 1 } }, true
end
active = true
for _, view in ipairs({ "friends", "recent_allies" }) do
	local layout = { columns = {
		{ id = "status", width = 100, visible = true }, { id = "name", width = 100, visible = true },
		{ id = "zone", width = 100, visible = true }, { id = "class", width = 100, visible = true },
	} }
	model:SaveLayout(view, layout)
	local scrollBox = New()
	scrollBox:SetWidth(300)
	local host = model:Configure(New(), view, scrollBox, New())
	host.headerClip:SetWidth(264)
	local function Tick(elapsed) host.header:GetScript("OnUpdate")(host.header, elapsed or .016) end
	local header, grip = host.headers[1], host.headers[1].resizeGrip
	host.offset = 15; model:PositionCells(host)
	Check(header:GetWidth() == 100 and header.point[4] == -15 and header.insets[1] == 15
		and host.headers[3].insets[2] == 21, view .. " viewport clips header input while preserving full column geometry")
	host.offset = 0; model:PositionCells(host)
	header:GetScript("OnEnter")(header); header:GetScript("OnLeave")(header)
	cursorX = 100
	grip:GetScript("OnEnter")(grip); grip:GetScript("OnMouseDown")(grip, "LeftButton")
	cursorX = 300; Tick()
	Check(not grip:IsShown() and grip.pendingWidth == 300, view .. " resize keeps tracking when the handle exits the viewport")
	cursorX = 325; leftDown = false; Tick(); leftDown = true
	grip:GetScript("OnLeave")(grip)
	Check(model:GetLayout(view).columns[1].width == 325 and not host.header:GetScript("OnUpdate"),
		view .. " release outside the handle saves the final width and clears tracking")
	model:SaveLayout(view, layout)
	local gripMouseDown = grip:GetScript("OnMouseDown")
	cursorX = 100; gripMouseDown(grip, "LeftButton"); cursorX = 180; Tick()
	host.header:Hide()
	Check(grip.pendingWidth == nil and model:GetLayout(view).columns[1].width == 100 and not host.header:GetScript("OnUpdate"),
		view .. " hiding the Table viewport cancels resize without saving")
	model:Configure(host.parent, view, scrollBox, host.scrollBar)
	cursorX = 100; gripMouseDown(grip, "LeftButton"); cursorX = 135; Tick()
	grip:GetScript("OnMouseUp")(grip, "LeftButton")
	Check(model:GetLayout(view).columns[1].width == 135, view .. " releasing on the handle commits immediately")
	model:SaveLayout(view, layout)
	cursorX = 25
	header:GetScript("OnMouseDown")(header, "LeftButton")
	cursorX = 220; Tick()
	Check(host.ghost and host.ghost:IsShown(), view .. " drag callbacks construct and position the native column ghost")
	Check(host.marker.point[4] == 199, view .. " marker previews insertion before the third visible column")
	header:GetScript("OnMouseUp")(header, "LeftButton")
	header:GetScript("OnClick")(header, "LeftButton")
	local moved = model:GetLayout(view)
	Check(moved.columns[2].id == "status" and moved.columns[3].id == "zone" and not moved.sort and not host.ghost:IsShown(),
		view .. " the column lands at the marker, then the ghost clears without sorting")
	model:SaveLayout(view, layout)
	cursorX = 25; header:GetScript("OnMouseDown")(header, "LeftButton")
	cursorX = 262; for _ = 1, 8 do Tick(.05) end
	Check(not header:IsShown() and host.ghost:IsShown(), view .. " edge panning keeps drag alive after clipping the source header")
	leftDown = false; Tick(); leftDown = true
	Check(model:GetLayout(view).columns[4].id == "status" and not host.ghost:IsShown(), view .. " dropping at the far edge moves after the last column")
	model:SaveLayout(view, layout)
	host.slider:SetScrollPercentage(0, true)
	cursorX = 25; header:GetScript("OnMouseDown")(header, "LeftButton")
	cursorX = 220; Tick(); cursorY = 200
	leftDown = false; Tick(); leftDown = true; cursorY = 12
	Check(model:GetLayout(view).columns[1].id == "status" and not host.ghost:IsShown(), view .. " releasing outside the header row cancels the move")
	header:GetScript("OnClick")(header, "RightButton")
	Check(#menuItems > 3, view .. " context menus pass text, callbacks and checkbox predicates to MenuUtil")
	Check(scopes[1] == BFL.L.TABLE_SCOPE_COLUMN and scopes[2] == BFL.L.TABLE_SCOPE_VIEW, "separate scopes")
	menuActions[BFL.L.TABLE_COLUMNS]()
	menuActions[BFL.L.TABLE_RESET_SORT]()
	local custom = model:GetLayout(view)
	for i = 1, 3 do custom.columns[i].width = 95 + i * 10 end
	custom.columns[2].autoWidth = true
	model:SaveLayout(view, custom)
	menuActions[BFL.L.TABLE_AUTO_WIDTH]()
	local before = model:GetLayout(view).columns
	Check(before[1].autoWidth and before[2].autoWidth and not before[3].autoWidth, "toggle applies to one column")
	menuActions[BFL.L.TABLE_RESET_WIDTHS]()
	Check(popup.dialog.text == BFL.L.TABLE_CONFIRM_WIDTHS and popup.dialog.hideOnEscape, "reset requires confirmation")
	if popup.dialog.OnCancel then popup.dialog.OnCancel(nil, popup.data) end
	local kept = model:GetLayout(view).columns
	for i = 1, 3 do
		Check(kept[i].width == before[i].width and kept[i].autoWidth == before[i].autoWidth, "cancelling preserves size and mode")
	end
	menuActions[BFL.L.TABLE_RESET_WIDTHS]()
	popup.dialog.OnAccept(nil, popup.data)
	for _, column in ipairs(model:GetLayout(view).columns) do
		Check(not column.width and not column.autoWidth, "reset includes automatic sizing")
	end
	model:PromptNameView(view)
	local namedPopup = popup
	local dialog = New()
	dialog.data = namedPopup.data
	dialog.EditBox = New(dialog, "EditBox")
	dialog.button1 = New(dialog, "Button")
	dialog.button1:SetScript("OnClick", function() namedPopup.dialog.OnAccept(dialog, namedPopup.data) end)
	namedPopup.dialog.OnShow(dialog, namedPopup.data)
	Check(not dialog.button1:IsEnabled() and dialog.EditBox.focused, "empty names disable acceptance and focus the edit box")
	dialog.EditBox:SetText("Compact")
	namedPopup.dialog.EditBoxOnTextChanged(dialog.EditBox)
	Check(dialog.button1:IsEnabled(), "a new name can be saved")
	namedPopup.dialog.EditBoxOnEnterPressed(dialog.EditBox)
	Check(model:LoadNamedView(view, "Compact") and model:DeleteNamedView(view, "Compact"), "Enter saves the named view for this tab")
	model.editorView, model.editorID = view, nil
	model:CreateColumn()
	local id = model.editorID
	model:ConfirmReset(view, id)
	Check(popup and popup.data.id == id, view .. " reset confirmation supplies its required dialog payload")
	popup.dialog.OnAccept(nil, popup.data)
	Check(model:FindColumn(view, id) == nil, view .. " confirmation callbacks operate on the requested column")
	local preview = model:RenderPreview(New())
	preview:Release(); preview:Release()
end
Check(tooltipLines > 0, "header and resize tooltips receive readable text")

do
	local view = "friends"
	local layout = { columns = { { id = "name", width = 90, visible = true, hideHeader = true, fontSize = 24 } } }
	model:SaveLayout(view, layout)
	local items = {
		{ friend = { name = "Short", connected = true } },
		{ friend = { name = string.rep("W", 20), connected = true } },
	}
	local provider = { Enumerate = function() return ipairs(items) end }
	local box = New()
	function box:GetDataProvider() return provider end
	box:SetWidth(300)
	local host = model:Configure(New(), view, box, New())
	local header = host.headers[1]
	local grip = header.resizeGrip
	grip:GetScript("OnMouseDown")(grip, "LeftButton")
	grip:GetScript("OnDoubleClick")(grip, "LeftButton")
	Check(not host.finishInteraction and model:FindReadColumn(view, "name").width == 250,
		"double-click fits the offscreen value with the active column font and cancels drag tracking")
	model:SetColumnWidth(view, "name", 90)
	header:GetScript("OnClick")(header, "RightButton")
	menuActions[BFL.L.TABLE_FIT_WIDTH]()
	Check(model:FindReadColumn(view, "name").width == 250, "the native column menu also fits the selected column")

	local friends = modules.FriendsList
	local previousSelf = friends.GetTableSelfRecord
	local selfName = string.rep("W", 24)
	friends.GetTableSelfRecord = function(_, buttonType)
		if buttonType == 7 then
			return { bflSelf = true, type = "bnet", name = selfName, characterName = "Liora Winterflower", connected = true }
		end
	end
	items[3] = { buttonType = 7 }
	grip:GetScript("OnDoubleClick")(grip, "LeftButton")
	Check(model:FindReadColumn(view, "name").width == 298 and not items[3].friend,
		"double-click measures the self row without promoting it to a friend")
	local character = { id = "character", visible = true, hideHeader = true, fontSize = 22 }
	local function CharacterWidth()
		return model:MeasureContentWidths(host, { character }, { columns = { character } }).character
	end
	items[1].friend.characterName, items[2].friend.characterName = "Jaina", "Tyrande"
	Check(CharacterWidth() == 208, "the Character column fits the longer local name in its own font")
	character.fontSize = 16
	Check(CharacterWidth() == 154, "the local character is remeasured after a font change")
	items[3] = nil
	Check(CharacterWidth() == BFL.TableFields.character.min, "a search hiding the self row releases its extra width")
	model:SetColumnWidth(view, "name", 250)

	model.editorView, model.editorID = view, "name"
	model.drafts["friends:name"] = nil
	local draft = model:Draft()
	draft.autoWidth = true
	Check(not model:FindReadColumn(view, "name").autoWidth and model:ApplyDraft(),
		"automatic width waits for Apply in the editor")
	local timer = assert(host.contentWidthTimer)
	model:QueueContentWidthUpdate(box)
	Check(host.contentWidthTimer == timer, "repeated row refreshes share one measurement timer")
	timer.callback()
	Check(host.geometry[1].width == 250 and model:FindReadColumn(view, "name").autoWidth and draft.fontSize == 24,
		"fitting cooperates with the saved font size")

	items[3] = { buttonType = 7 }
	model:UpdateContentWidths(host)
	Check(host.geometry[1].width == 298, "automatic width includes the self row")
	selfName = "You"
	model:UpdateContentWidths(host)
	Check(host.geometry[1].width == 250, "a wider friend still determines automatic width")
	items[3] = nil
	friends.GetTableSelfRecord = previousSelf
	items[2] = nil
	model:QueueContentWidthUpdate(box)
	host.contentWidthTimer.callback()
	Check(host.geometry[1].width == BFL.TableFields.name.min and model:FindReadColumn(view, "name").width == 250,
		"automatic width shrinks after filtering without saving the measured size")
	model:SetColumnWidth(view, "name", 110)
	Check(host.geometry[1].width == 110 and not model:FindReadColumn(view, "name").autoWidth,
		"manual resizing leaves the column at a fixed width")
	header:GetScript("OnClick")(header, "RightButton")
	menuActions[BFL.L.TABLE_AUTO_WIDTH]()
	timer = assert(host.contentWidthTimer)
	model:ReleaseWindowMeasurements()
	Check(host.contentWidthTimer == nil and timer.cancelled, "closing clears pending column measurements")
end


-- Direct table interactions update the existing editor and defer work while hidden.
do
	local view = "friends"
	model.editorView, model.editorID = view, "zone"
	model:SaveLayout(view, model:DefaultLayout(view))
	local parent, rows, layouts = New(), {}, 0
	editor:Build(parent, rows, function() layouts = layouts + 1 end)
	local preview, selector = editor.preview, editor.focusRows["table.selected"]
	local count = #frames
	local function FindRow(id)
		for _, row in ipairs(rows) do if row.entry and row.entry.id == id then return row end end
	end
	local zone, name = assert(FindRow("zone")), assert(FindRow("name"))
	parent:Hide()
	model:SetVisible(view, "zone", false)
	Check(editor.refreshTimer == nil and editor.pendingRefresh and zone:GetValue(), "hidden editor defers visibility changes without allocating a timer")
	parent:Show()
	parent:GetScript("OnShow")(parent)
	assert(editor.refreshTimer).callback()
	Check(not zone:GetValue() and editor.preview == preview and #frames == count and layouts == 0,
		"reopening applies the saved checkbox in place and reuses the preview")
	model:SetVisible(view, "zone", true)
	model:SetColumnWidth(view, "zone", 128)
	local timer = assert(editor.refreshTimer)
	parent:Hide()
	timer.callback()
	Check(not zone:GetValue() and editor.pendingRefresh, "closing before the timer fires postpones the refresh")
	parent:Show()
	parent:GetScript("OnShow")(parent)
	assert(editor.refreshTimer).callback()
	Check(zone:GetValue() and editor.focusRows["table.selected"] == selector,
		"pending changes coalesce and retain the selected column control")
	model:ToggleSort(view, "name")
	model:ResetSort(view)
	model:SetColumnWidth("recent_allies", "zone", 154)
	Check(editor.refreshTimer == nil, "sorting and edits in the other view leave the editor untouched")
	model:MoveColumn(view, "zone", "name", false)
	assert(editor.refreshTimer).callback()
	Check(zone.columnOrder < name.columnOrder and FindRow("name") == name and layouts == 1,
		"reordering moves the existing rows and relayouts the editor once")
	model:CreateColumn()
	assert(editor.refreshTimer).callback()
	Check(editor.focusRows["table.title"] and editor.focusRows["table.format"] and editor.preview == preview,
		"adding a custom column shows its fields and preserves the preview")
	local customID = model.editorID
	model:Draft().title = "Pending title"
	selector = editor.focusRows["table.selected"]
	selector.choose("name")
	assert(editor.refreshTimer).callback()
	Check(editor.focusRows["table.title"] == nil and model.drafts[view .. ":" .. customID].title == "Pending title",
		"selecting a built-in column hides custom fields and preserves the unrelated draft")
	selector.choose(customID)
	assert(editor.refreshTimer).callback()
	Check(editor.focusRows["table.title"].Input.text == "Pending title",
		"returning to a custom column restores its draft in the existing input")
end

-- The editor previews and commits the same before/after insertion semantics.
do
	model.editorView, model.editorID = "friends", nil
	model:SaveLayout("friends", model:DefaultLayout("friends"))
	local startFrame = #frames
	local rows = {}
	editor:Build(New(), rows, function() end)
	local handles = {}
	for index = startFrame + 1, #frames do
		local widget = frames[index]
		if widget:GetScript("OnDragStart") then handles[#handles + 1] = widget end
	end
	local source, target = handles[1], handles[3].parent
	local hovered = target
	BFL.IsRegionMouseOver = function(_, region) return region == hovered end
	cursorY = 30
	source:GetScript("OnDragStart")(source)
	source:GetScript("OnUpdate")(source)
	Check(target.marker:IsShown() and target.marker.point[3] == "TOPRIGHT", "editor marks the upper half as insertion before")
	source:GetScript("OnDragStop")(source)
	Check(model:GetLayout("friends").columns[2].id == "status", "editor inserts before the marked column when dragging downward")
	model:SaveLayout("friends", model:DefaultLayout("friends"))
	cursorY = 10
	source:GetScript("OnDragStart")(source)
	source:GetScript("OnUpdate")(source)
	Check(target.marker:IsShown() and target.marker.point[3] == "BOTTOMRIGHT", "editor marks the lower half as insertion after")
	hovered = nil
	source:GetScript("OnDragStop")(source)
	Check(model:GetLayout("friends").columns[1].id == "status" and not target.marker:IsShown(), "editor drop outside the list clears the stale target")
	BFL.IsRegionMouseOver = nil
	cursorY = 12
end

do
	local class = model:FindColumn("friends", "class")
	local faction = model:FindColumn("friends", "faction")
	local row = New(nil, "Button")
	row:SetWidth(200)
	local host = { view = "friends", offset = 0, rows = {}, geometry = {
		{ column = class, x = 0, width = 90 }, { column = faction, x = 90, width = 85 },
	}, actionGutter = 0 }
	local record = { name = "Aster", type = "bnet", factionName = "", gameAccountInfo = {
		classFile = "MAGE", className = "Mage", factionName = "Horde",
	} }
	local context, _, visual = model:Context("friends", record)
	model:InitializeRow(row, host, context, visual)
	local classCell, factionCell = row.tableCells[1], row.tableCells[2]
	Check(classCell.icon:IsShown() and classCell.icon.atlas == "classicon-MAGE"
		and factionCell.icon:IsShown() and factionCell.icon.texture:find("PlusManz-Horde", 1, true)
		and not classCell.text and not factionCell.text, "Class and Faction render only the account icons")
	host.geometry[1].column, host.geometry[2].column = faction, class
	model:LayoutRow(row, host)
	Check(classCell.icon.uv[1] == 0 and classCell.icon.uv[2] == 1 and factionCell.icon.atlas == "classicon-MAGE",
		"reordering icon columns resets texture coordinates on reused cells")
	host.geometry[1].column.alignment = "RIGHT"
	model:LayoutRow(row, host)
	Check(classCell.icon.point[1] == "LEFT" and classCell.icon.point[2] == 67,
		"right alignment moves the Faction icon inside the right edge")
	Check(model:Cell({ format = "%class% %faction%" }, context) == "Mage Horde" and not model:CanWrap(class) and not model:CanWrap(faction),
		"icon columns keep text values for formats and disable wrapping")
	local unavailable, _, unavailableVisual = model:Context("friends", { name = "Unknown", type = "bnet", classFile = "ROGUE", className = "Rogue" })
	model:InitializeRow(row, host, unavailable, unavailableVisual)
	Check(not factionCell.icon:IsShown() and unavailable.class == "Rogue", "unavailable class atlases leave the cell blank and keep its class name")
	local unknown, _, unknownVisual = model:Context("friends", { name = "Unknown", type = "bnet" })
	model:InitializeRow(row, host, unknown, unknownVisual)
	Check(not classCell.icon:IsShown() and not factionCell.icon:IsShown(), "reused cells hide icons when the source has no class or faction")

	local packs = modules.ClassIconPacks
	local loaded, missing = false, false
	env.C_AddOns = { IsAddOnLoaded = function(name) return loaded and name == "JiberishIcons" end }
	env.JiberishIcons = { {
		mergedStylePacks = { class = { path = "Class/", styles = {
			fabled = { name = "Fabled" }, custom = { name = "Custom", path = "Custom/" },
		} } },
		GetIdentityIcon = function(_, classFile, race, style)
			assert(classFile == "MAGE" and race == nil and style == "custom")
			return { texCoords = { .2, .4, .2, .6, .3, .4, .3, .6 } }, missing and "Class/fabled" or "Custom/custom", 1024
		end,
	} }
	saved.tableClassIconStyle = "jiberish:custom"
	Check(not packs:HasChoices() and packs:GetSelection() == "blizzard" and saved.tableClassIconStyle == "jiberish:custom",
		"an unloaded pack falls back without erasing the saved choice")
	loaded = true
	local _, order = packs:GetChoices()
	Check(packs:HasChoices() and packs:GetSelection() == "jiberish:custom" and table.concat(order, ",") == "blizzard,jiberish:custom,jiberish:fabled",
		"the loaded pack exposes its alphabetical class styles, with Blizzard first")
	model:InitializeRow(row, host, context, visual)
	Check(factionCell.icon.texture == "Custom/custom" and #factionCell.icon.uv == 8 and factionCell.icon.uv[1] == .2,
		"Table applies the class pack sheet and its eight texture coordinates")
	Load("Utils/BrokerUtils.lua")
	Check(BFL.BrokerUtils.GetClassIcon("MAGE", 16) == "|TCustom/custom:16:16:0:0:1024:1024:205:307:410:614|t",
		"both brokers use the same style and convert its UVs for inline textures")
	local rosterIcon = New(nil, "Texture")
	Check(BFL.ClassUtils:ApplyClassIcon(rosterIcon, "MAGE") and rosterIcon.texture == "Custom/custom",
		"the shared class renderer applies the pack independently of Table and Modern")
	local provider = env.JiberishIcons[1]
	provider.mergedStylePacks.spec = { path = "Spec/", styles = { fabledspecializations = { name = "Specializations" } } }
	local getClass = provider.GetIdentityIcon
	function provider:GetIdentityIcon(token, race, style, spec)
		if not spec then return getClass(self, token, race, style) end
		assert(token == "MAGE" and spec == 64 and style == "fabledspecializations")
		return { texCoords = { .1, .2, .1, .3, .2, .2, .2, .3 } }, missing and "Class/fabled" or "Spec/fabledspecializations", 1024
	end
	Check(packs.ApplySpec and packs:ApplySpec(rosterIcon, "MAGE", 64) and rosterIcon.texture == "Spec/fabledspecializations",
		"Known characters use the specialization sheet for the selected Jiberish class style")
	missing = true
	Check(not packs:ApplySpec(rosterIcon, "MAGE", 64), "A class fallback never substitutes for the spec icon")
	model:LayoutRow(row, host)
	Check(factionCell.icon.atlas == "classicon-MAGE" and factionCell.icon.uv[1] == 0,
		"missing pack media recovers Blizzard's atlas and coordinates on the same cell")
	saved.tableClassIconStyle, env.JiberishIcons, env.C_AddOns = nil, nil, nil
end

-- Use the full Recent Allies initializer rather than the earlier recycle stub.
local color = {
	GetRGBA = function() return 0.5, 0.5, 0.5, 1 end,
	GetRGB = function() return 0.5, 0.5, 0.5 end,
	WrapTextInColorCode = function(_, text) assert(type(text) == "string" or type(text) == "number"); return tostring(text) end,
	colorStr = "ff69ccf0",
}
env.NORMAL_FONT_COLOR, env.FRIENDS_GRAY_COLOR = color, color
BFL.FRIENDS_WOW_BACKGROUND_COLOR, BFL.FRIENDS_OFFLINE_BACKGROUND_COLOR = color, color
env.GetClassColorObj = function() return color end
BFL.ClassUtils.GetClassColorByFile = function() return color end
env.C_CreatureInfo = {}
for _, name in ipairs({ "GetClassInfo", "GetRaceInfo", "GetFactionInfo" }) do
	env.C_CreatureInfo[name] = function(id)
		contracts:Validate({ kind = "C_CreatureInfo" }, name, id)
		return { className = "Mage", classFile = "MAGE", raceName = "Human", name = "Alliance" }
	end
end
env.GetServerTime, env.SECONDS_PER_DAY = function() return 10000 end, 86400
env.SecondsToTime = function(seconds) assert(type(seconds) == "number" and seconds >= 0); return tostring(seconds) end
for _, name in ipairs({ "GameTooltip_AddHighlightLine", "GameTooltip_AddNormalLine", "GameTooltip_AddErrorLine" }) do
	env[name] = function(tooltip, text) tooltip:AddLine(text) end
end
env.GameTooltip_AddBlankLineToTooltip = function() end
allyRow.CharacterData.Dividers = {}
for _, key in ipairs({ "Name", "Class", "Level", "NameDivider", "LevelDivider", "MostRecentInteraction", "Location" }) do
	allyRow.CharacterData[key] = New(allyRow.CharacterData, "FontString")
end
for _, key in ipairs({ "PinDisplay", "FriendRequestPendingDisplay" }) do
	local display = New(allyRow.StateIconContainer)
	display.Icon = New(display, "Texture"); allyRow.StateIconContainer[key] = display
end
for _, key in ipairs({ "normalSlot", "pushedSlot", "disabledSlot", "highlightSlot" }) do allyRow.PartyButton[key] = New(allyRow.PartyButton, "Texture") end
env.BetterFriendsFrame.RecentAlliesFrame = recentFrame
local recentHost = model:Configure(recentFrame, "recent_allies", recentFrame.ScrollBox, recentFrame.ScrollBar)
local function SizeRecentAlliesActions(allies)
	local getAllies, createProvider = recent.GetFilteredRecentAllies, env.CreateDataProvider
	recent.GetFilteredRecentAllies = function() return allies, true end
	env.CreateDataProvider = function() return { Insert = function() end } end
	local _, stateIconCount = recent:BuildDataProvider()
	recent.GetFilteredRecentAllies, env.CreateDataProvider = getAllies, createProvider
	model:SetRecentAlliesStateIconCount(recentFrame.ScrollBox, stateIconCount)
end
SizeRecentAlliesActions({ { stateData = { hasFriendRequestPending = true } }, { stateData = { pinExpirationDate = 11000 } } })
Check(recentHost.actionGutter == 48 and recentHost.gear:GetWidth() == 44,
	"state icons share one slot and the column menu covers their header space")
for _, online in ipairs({ true, false }) do
	local data = { _isMock = true, characterData = { name = "Asteria", fullName = "Asteria-Home", classID = 8, raceID = 1, level = 39 },
		stateData = { isOnline = online, pinExpirationDate = 11000, friendRequestSentThisSession = true },
		interactionData = { interactions = {} } }
	SizeRecentAlliesActions({ data })
	model:UpdateRecentRow(recent, allyRow, data)
	recent:BuildTooltip(allyRow, env.GameTooltip)
	allyRow.PartyButton:GetScript("OnEnter")(allyRow.PartyButton)
	allyRow.PartyButton:GetScript("OnLeave")(allyRow.PartyButton)
	allyRow.StateIconContainer.PinDisplay:GetScript("OnEnter")(allyRow.StateIconContainer.PinDisplay)
	allyRow.StateIconContainer.PinDisplay:GetScript("OnLeave")(allyRow.StateIconContainer.PinDisplay)
	Check(allyRow.NormalTexture:GetAlpha() == 0 and not allyRow.CharacterData:IsShown(), "the full Recent Allies initializer preserves Table's Modern surface")
	Check(not allyRow.PartyButton:IsEnabled(), "preview identities cannot enable native invitations")
	local state = allyRow.StateIconContainer
	Check(state:IsShown() and state.PinDisplay:IsShown() and state.FriendRequestPendingDisplay:IsShown()
		and state.point[2] == allyRow.PartyButton and allyRow.tableActionGutter >= 67,
		"Recent Allies state icons stay beside the invite button outside the scrollable columns")
	Check(state.PinDisplay.Icon.texture == (online and "friendslist-recentallies-pin" or "friends-icon-pinned-dis"),
		"Recent Allies shows the Modern expiring pin and offline variants")
	data.stateData.isOnline = true
	data.stateData.pinExpirationDate = env.GetServerTime() + 8 * env.SECONDS_PER_DAY
	data.stateData.friendRequestSentThisSession, data.stateData.hasFriendRequestPending = nil, true
	model:UpdateRecentRow(recent, allyRow, data)
	Check(state.PinDisplay.Icon.texture == "friends-icon-pinned" and state.FriendRequestPendingDisplay:IsShown(),
		"Recent Allies shows a regular pin and supports the earlier pending request field")
end
local regionalNames = false
BFL.AreRegionalUniqueNamesEnabled = function() return regionalNames end
local allyNames = { characterData = { name = "Asteria", fullName = "Asteria-Home" } }
SizeRecentAlliesActions({ allyNames })
model:UpdateRecentRow(recent, allyRow, allyNames)
Check(not allyRow.StateIconContainer:IsShown() and recentHost.actionGutter == 36 and allyRow.tableActionGutter == 36
	and recentHost.headerClip.point[2] == -36 and recentHost.gear.point[2] == recentHost.header
	and recentHost.viewport == env.BetterFriendsFrame.ScrollFrame,
	"without state icons the header and recycled rows recover the action space")
Check(allyRow.tableContext.name == "Asteria", "Table keeps the short name with regional names disabled")
local classContext = model:Context("recent_allies", { characterData = { name = "Asteria", classID = 8 }, stateData = { isOnline = true } })
Check(classContext.class == "|cff69ccf0Mage|r", "online Recent Allies class cells use the class color")
regionalNames = true
model:UpdateRecentRow(recent, allyRow, allyNames)
Check(allyRow.tableContext.name == "Asteria-Home" and allyRow.CharacterData.Name.text == allyRow.tableContext.name,
	"Modern and Table share the full Recent Allies display name with regional names enabled")
model:UpdateRecentRow(recent, allyRow, { characterData = { name = "Asteria" } })
Check(allyRow.tableContext.name == "Asteria", "Table falls back to a readable short name when fullName is unavailable")
do
	local ally = { characterData = { guid = "Player-1", name = "Asteria", fullName = "Asteria-Home", realmName = "Home" },
		stateData = { isOnline = true, currentLocation = "Public zone" },
		interactionData = { note = "Private note", interactions = { { description = "Public activity", timestamp = 999 } } } }
	BFL.Modules = modules
	env.BetterFriendlistDB = { streamerModeActive = false }
	Load("Modules/StreamerMode.lua")
	local streamer = BFL.StreamerMode
	streamer.UpdateState = function() end
	local refresh = recent.Refresh
	local refreshCount, opened, closed = 0, 0, 0
	local tooltip = env.BFL_Tooltip
	local history = { Hide = function(self) self.visible = false end, visible = true }
	recent.activityFrame = history
	recent.tooltipOwner = allyRow
	tooltip.GetOwner = function() return allyRow end
	tooltip.Hide = function() closed = closed + 1 end
	recentFrame.IsVisible = function() return true end
	recent.Refresh = function(_, frame, retain)
		assert(frame == recentFrame and retain)
		refreshCount = refreshCount + 1
		model:UpdateRecentRow(recent, allyRow, ally)
	end
	BFL.OpenContextMenu = function() opened = opened + 1 end
	streamer:Toggle()
	Check(refreshCount == 1 and not history.visible and closed == 1, "enabling Streamer Mode refreshes visible Recent Allies and hides open personal details")
	local context = allyRow.tableContext
	Check(context.name == "Asteria-Home" and context.note == "" and context.zone == "Public zone"
		and context.interaction == "Public activity", "Table keeps public Recent Allies fields and hides the ordinary note")
	Check(allyRow.CharacterData.Name.text == "Asteria-Home" and allyRow.CharacterData.MostRecentInteraction.text == "Public activity"
		and allyRow.CharacterData.Location.text == "Public zone", "Modern cards keep the same public details")
	recent:OpenMenu(allyRow)
	Check(opened == 1, "Recent Allies can open their character menu while streaming")
	streamer:Toggle()
	recent:OpenMenu(allyRow)
	Check(refreshCount == 2 and allyRow.tableContext.name == "Asteria-Home" and allyRow.tableContext.note == "Private note" and opened == 2,
		"disabling Streamer Mode restores the note and keeps the character menu")
	recent.Refresh, recent.activityFrame, recent.menuOwner, recent.tooltipOwner = refresh, nil, nil, nil
	tooltip.GetOwner, tooltip.Hide = nil, env.GameTooltip_Hide
	BFL.StreamerMode, BFL.OpenContextMenu = nil, nil
	modules.StreamerMode, env.BetterFriendlistDB = nil, nil
end
BFL.AreRegionalUniqueNamesEnabled = nil
do
	local friends = modules.FriendsList
	local picked
	friends.SetFriendGameIcon = function(_, texture, record, _, account)
		texture:SetTexture((account or record.gameAccountInfo).clientProgram); texture:Show()
	end
	friends.ShowGameAccountPicker = function(_, _, record, accounts) picked = { record, accounts } end
	local primary = { clientProgram = "WoW", gameAccountID = 1, richPresence = "WoW" }
	local record = { uid = "bnet_Test", type = "bnet", name = "Test", connected = true, isFavorite = true,
		gameAccountInfo = primary, numGameAccounts = 3, gameAccounts = {
			primary, { clientProgram = "Fen", gameAccountID = 2, richPresence = "Diablo IV" }, { clientProgram = "App", gameAccountID = 3 },
		} }
	local row = New()
	row.tableRecord, row.tableConnected = record, true
	local host = { view = "friends", geometry = { { column = { id = "game" }, x = 0, width = 190 } }, rows = {}, offset = 0 }
	local context, _, visual = model:Context("friends", record)
	model:InitializeRow(row, host, context, visual)
	local cell = row.tableCells[1]
	Check(cell.accountPicker:IsShown() and not cell.accountBadges and not cell.text:IsShown()
		and cell.icon.texture == "WoW" and cell.additionalGameIcons[1].texture == "Fen"
		and cell.additionalGameIcons[1]:IsShown() and cell.accountPicker:GetWidth() == 42,
		"the Game column shows both games without badges when they each have one account")
	Check(context.accountdetails == "Diablo IV", "game details remain available for tooltips")
	cell.accountPicker:GetScript("OnClick")(cell.accountPicker)
	Check(picked[1] == record and #picked[2] == 2, "Game click reuses the Modern picker with the displayed contact's accounts")
	row:SetWidth(76)
	model:LayoutRow(row, host)
	Check(cell:GetWidth() == 190 and cell.additionalGameIcons[1]:IsShown() and not cell.accountPicker:IsShown(),
		"the icon strip keeps its position as the viewport narrows")
	host.offset = 84
	model:LayoutRow(row, host)
	Check(cell.point[4] == -84 and cell.accountPicker:IsShown() and cell.accountPicker.insets[1] == 10,
		"left clipping narrows the icon strip's hit area")
	host.offset = 130
	model:LayoutRow(row, host)
	Check(cell:GetWidth() == 190 and not cell.accountPicker:IsShown(), "offscreen icons cannot receive clicks")
	local wowAlt = { clientProgram = "WoW", gameAccountID = 4, subIcon = 1 }
	table.insert(record.gameAccounts, wowAlt)
	table.insert(record.gameAccounts, wowAlt)
	table.insert(record.gameAccounts, { clientProgram = "WoW", gameAccountID = 5, isOnline = false })
	table.insert(record.gameAccounts, { clientProgram = "Fen", gameAccountID = 6 })
	context, _, visual = model:Context("friends", record)
	host.offset = 0
	row:SetWidth(640)
	model:InitializeRow(row, host, context, visual)
	local wowBadge = cell.accountBadges[cell.icon]
	local diabloBadge = cell.accountBadges[cell.additionalGameIcons[1]]
	Check(#cell.additionalGameIcons == 1 and wowBadge.text == "2" and diabloBadge.text == "2"
		and wowBadge:IsShown() and diabloBadge:IsShown() and #visual.accounts == 4,
		"each game gets its own badge, excluding launcher, offline and repeated account records")
	saved.showMultiAccountBadge = false
	model:LayoutRow(row, host)
	Check(cell.additionalGameIcons[1]:IsShown() and not wowBadge:IsShown() and not diabloBadge:IsShown(),
		"turning off badges keeps the game icons")
	saved.showMultiAccountBadge = nil
	saved.showMultiAccountInfo = false
	model:LayoutRow(row, host)
	Check(not cell.additionalGameIcons[1]:IsShown() and wowBadge:IsShown() and not diabloBadge:IsShown(),
		"the main icon keeps its own count when additional games are hidden")

	host.geometry[1].column.id, host.geometry[1].width = "accountdetails", 80
	context, _, visual = model:Context("friends", record)
	model:InitializeRow(row, host, context, visual)
	Check(cell.text.text == "+3" and cell.text:IsShown() and cell.text.justifyH == "CENTER" and cell.accountPicker:IsShown()
		and not cell.icon:IsShown() and not wowBadge:IsShown(),
		"Multi-Account shows only the additional picker accounts independently of the Modern detail setting")
	picked = nil
	cell.accountPicker:GetScript("OnClick")(cell.accountPicker)
	Check(picked and picked[1] == record and #picked[2] == 4, "clicking the count opens the existing picker with all distinct online accounts")
	row.tablePreview = true
	model:LayoutRow(row, host)
	Check(cell.text.text == "+3" and not cell.accountPicker:IsShown(), "the column preview shows a passive count")
	row.tablePreview = nil
	host.offset = 90
	model:LayoutRow(row, host)
	Check(not cell.accountPicker:IsShown(), "a scrolled-out count cannot intercept mouse clicks")
	host.offset = 0

	local previousAccounts = record.gameAccounts
	record.gameAccounts = { primary }
	context, _, visual = model:Context("friends", record)
	model:InitializeRow(row, host, context, visual)
	Check(cell.text.text == "" and not cell.accountPicker:IsShown(), "a reused row with one active account has an empty cell and no hit target")
	picked = nil
	cell.accountPicker:GetScript("OnClick")(cell.accountPicker)
	Check(not picked, "a stale click cannot reopen the picker for a single account")
	record.gameAccounts = previousAccounts
	host.geometry[1].column.id, host.geometry[1].width = "game", 190
	saved.showMultiAccountInfo = nil
	context, _, visual = model:Context("friends", record)
	model:InitializeRow(row, host, context, visual)
	host.offset = 0
	row:SetWidth(640)
	row.tablePreview = true
	model:LayoutRow(row, host)
	Check(not cell.accountPicker:IsShown(), "the draft preview never exposes an active game picker")
	row.tablePreview = nil
	host.geometry[1].column.id = "name"
	model:LayoutRow(row, host)
	Check(not cell.accountPicker:IsShown() and not wowBadge:IsShown() and not diabloBadge:IsShown() and not cell.additionalGameIcons[1]:IsShown(),
		"reusing a Game cell clears picker, badge and secondary icons")
	Check(cell.favoriteIcon:IsShown(), "favorite names use a visible texture")
	local star = cell.favoriteIcon
	Check(cell.text.point[2] == 5 and star.point[1] == "LEFT" and star.point[2] == cell.text
		and star.point[3] == "LEFT" and star.point[4] == 44,
		"favorite names stay left-aligned and the star follows the rendered text")
	cell.text.wrappedWidth = 400
	model:LayoutRow(row, host)
	Check(star.point[4] == cell.text:GetWidth() + 4,
		"a long name reserves space for the star inside the right edge")
	host.geometry[1].column.wrap = true
	model:LayoutRow(row, host)
	cell.text.lineAreas = {
		{ left = 0, width = 100, bottom = 17, height = 14 },
		{ left = 2, width = 19, bottom = 2, height = 14 },
	}
	model:LayoutRow(row, host)
	Check(star.point[1] == "LEFT" and star.point[2] == cell.text and star.point[3] == "BOTTOMLEFT"
		and star.point[4] == 25 and star.point[5] == 9,
		"the star follows the last rendered line even when it is shorter than the first")
	host.geometry[2] = { column = { id = "favorite" }, x = 190, width = 76 }
	model:LayoutRow(row, host)
	Check(not cell.favoriteIcon:IsShown() and row.tableCells[2].favoriteIcon:IsShown()
		and row.tableCells[2].favoriteIcon.point[2] == 32,
		"showing the Favorite column moves the marker out of the Name cell")
	friends.SetFriendGameIcon, friends.ShowGameAccountPicker = nil, nil
end
-- Passive previews should reuse the same columns and respect trial settings.
do
	local previous = model:GetLayout("friends")
	model:SaveLayout("friends", { columns = {
		{ id = "character", visible = true, width = 300 },
		{ id = "name", visible = true, width = 200 },
		{ id = "zone", visible = false },
	} })
	local renderer = {
		settingsSample = true, settingsSampleStreamerMode = true,
		GetTableNameText = function(self, friend, separateCharacter)
			Check(self.settingsSample and separateCharacter, "Table delegates preview naming to the isolated receiver")
			return self.settingsSampleStreamerMode and "Masked Sample" or friend.name
		end,
	}
	renderer.sampleTableHost = model:CreateSettingsSampleHost(renderer, 180)
	local parent = New()
	local header = model:RenderSettingsSampleHeader(parent, 180)
	local row = New(parent, "Button")
	row:SetWidth(180)
	model:RenderSettingsSampleRow(renderer, row, { friend = { type = "bnet", name = "Hidden Sample", characterName = "Public Character", connected = true } })
	Check(#header.headers == 2 and header.headers[1].text == model:Label("character")
		and row.tableCells[1].columnID == "character" and row.tableCells[1].text.text == "Public Character"
		and row.tableCells[2].text.text == "Masked Sample", "Settings shows the public character beside the masked account in saved column order")
	Check(math.abs(row.tableCells[1]:GetWidth() + row.tableCells[2]:GetWidth() - 180) < 0.001
		and row.tablePreview and row.tableActionGutter == 0, "passive Settings rows fit the available width without live action controls")
	model:SaveLayout("friends", previous)
end
-- Wrapped text must use the same height for rendering, virtualization and preview.
for _, view in ipairs({ "friends", "recent_allies" }) do
	local box, outer = New(), New()
	local cleared, updated = 0, 0
	box.GetView = function() return { ClearElementExtentData = function() cleared = cleared + 1 end } end
	box.FullUpdate = function(_, immediately) assert(immediately == true); updated = updated + 1 end
	if view == "friends" then env.BetterFriendsFrame.ScrollFrame.ScrollBox = box
	else env.BetterFriendsFrame.RecentAlliesFrame.ScrollBox = box end
	local textColumn = view == "friends" and { id = "zone", visible = true, width = 210 }
		or { id = "custom:7000", visible = true, width = 210, title = "Details", format = string.rep("long text ", 16) }
	local layout = { columns = {
		{ id = "name", visible = true, width = 100 },
		textColumn,
	} }
	model:SaveLayout(view, layout)
	local host = model:Configure(outer, view, box, New())
	local record = view == "friends" and { type = "wow", name = "Aster", connected = true,
		areaName = "The Blinding Vale: TheStormingExpedition in the Eastern Kingdoms" }
		or { characterData = { name = "Aster", classID = 8, level = 39 }, stateData = { isOnline = true }, interactionData = { interactions = {} } }
	local row = New(nil, "Button"); row.tableRecord, row.tableConnected = record, true
	local context, _, visual = model:Context(view, record)
	model:InitializeRow(row, host, context, visual)
	Check(row:GetHeight() == model:RowHeight(), view .. " truncation retains the compact row height by default")
	local cell = row.tableCells[2]
	local singleLine = cell.text
	local positions, sizes, textWrites = 0, 0, 0
	local setPoint, setSize, setText = cell.SetPoint, cell.SetSize, singleLine.SetText
	cell.SetPoint = function(target, ...) positions = positions + 1; setPoint(target, ...) end
	cell.SetSize = function(target, ...) sizes = sizes + 1; setSize(target, ...) end
	singleLine.SetText = function(target, ...) textWrites = textWrites + 1; setText(target, ...) end
	model:LayoutRow(row, host)
	Check(positions == 0 and sizes == 0 and textWrites == 0, view .. " unchanged cells reuse their geometry and text")
	model.editorView, model.editorID = view, textColumn.id
	model:Draft().wrap = true
	assert(model:ApplyDraft())
	local multiLine = cell.text
	Check(multiLine ~= singleLine and multiLine:IsShown() and not singleLine:IsShown()
		and multiLine.text == singleLine.text and singleLine.maxLines == 1,
		view .. " Apply switches the visible cell to a separate wrapping region for the same text")
	local tall = row:GetHeight()
	Check(tall > model:RowHeight() and model:EntryHeight(view, record) == tall, view .. " wrapped rows and native extents agree")
	Check(row.tableCells[2].text.wordWrap and row.tableCells[2].text.nonSpaceWrap and row.tableCells[2].text.maxLines == 0, view .. " wrapping includes long unbroken text")
	Check(row.tableCells[2].text.height == 0, view .. " wrapped text uses its natural height without a second clipping limit")
	host.offset = 50; model:PositionCells(host)
	Check(row:GetHeight() == tall and row.tableCells[2].text:GetWidth() == 200, view .. " horizontal panning preserves full column wrapping width")
	local previousRender, previousRefresh = modules.FriendsList.RenderDisplay, recent.Refresh
	local providerRebuilds = 0
	local function TrackRebuild() providerRebuilds = providerRebuilds + 1 end
	modules.FriendsList.RenderDisplay, recent.Refresh = TrackRebuild, TrackRebuild
	local allyFrame = env.BetterFriendsFrame.RecentAlliesFrame
	allyFrame:Show()
	model:Draft().alignment = "RIGHT"
	assert(model:ApplyDraft())
	Check(providerRebuilds == 0 and model:FindColumn(view, textColumn.id).alignment == "RIGHT"
		and cell.text.justifyH == "RIGHT" and row:GetHeight() == tall, view .. " aligns wrapped text in place without rebuilding the provider")
	model:Draft().alignment = "CENTER"
	assert(model:ApplyDraft())
	Check(providerRebuilds == 0 and cell.text.justifyH == "CENTER", view .. " centers the existing wrapped text")
	local invalid = model:NormalizeLayout(view, { columns = { { id = "name", alignment = "unsupported" } } })
	Check(not invalid.columns[1].alignment and model:GetAlignment(invalid.columns[1]) == "LEFT",
		view .. " uses the default alignment for invalid saved data")
	model:SetColumnWidth(view, textColumn.id, 90)
	Check(providerRebuilds == 0 and model:FindColumn(view, textColumn.id).width == 90,
		view .. " saves a column width without rebuilding the data provider")
	Check(row:GetHeight() > tall and model:EntryHeight(view, record) == row:GetHeight(), view .. " narrowing a wrapped column updates rendering and cached native extents")
	assert(host.extentTimer).callback()
	Check(cleared == 1 and updated == 1, view .. " width changes refresh native extent caches once")
	local preview = model:RenderPreview(New())
	preview:Release()
	model:SetWrap(view, textColumn.id, false)
	Check(row:GetHeight() == model:RowHeight() and not row.tableCells[2].text.wordWrap
		and row.tableCells[2].text.height == model:RowHeight() and row.tableCells[2].text.maxLines == 1,
		view .. " disabling wrapping restores the one-line height and limit")
	Check(cell.text == singleLine and singleLine:IsShown() and not multiLine:IsShown(),
		view .. " Cut off text switches back to the original single-line region")
	model:Draft().wrap = true
	assert(model:ApplyDraft())
	Check(cell.text == multiLine and multiLine:IsShown() and not singleLine:IsShown()
		and row:GetHeight() == model:EntryHeight(view, record),
		view .. " reapplying Wrap text reuses the multiline region and its current row extent")
	model:SetWrap(view, textColumn.id, false)
	providerRebuilds = 0
	model:ResetColumnWidths(view)
	Check(providerRebuilds == 0 and not model:FindColumn(view, textColumn.id).width,
		view .. " resets widths without rebuilding the data provider")
	model:SetWrap(view, "name", true)
	model:SetWrap(view, textColumn.id, true)
	model:ToggleSort(view, "name")
	if host.extentTimer then host.extentTimer.callback() end
	providerRebuilds = 0
	local heightBeforeMove = row:GetHeight()
	model:MoveColumn(view, textColumn.id, "name", false)
	Check(providerRebuilds == 0, view .. " saves the new column order without rebuilding the data provider")
	Check(model:GetLayout(view).columns[1].id == textColumn.id and host.headers[1].column.id == textColumn.id
		and row.tableCells[1].text.wordWrap
		and row.tableCells[1].text.text == model:Cell(host.geometry[1].column, context),
		view .. " saves and applies the new column order to existing rows")
	Check(host.headers[2].text == model:Title(host.headers[2].column) .. " ^" and model:GetLayout(view).sort.id == "name",
		view .. " keeps the active sort on its column after reordering")
	Check(row:GetHeight() == heightBeforeMove and not host.extentTimer,
		view .. " moving wrapped columns at the same widths preserves row extents")
	model:MoveColumn(view, textColumn.id, "name", true)
	providerRebuilds = 0
	Check(model:SetVisible(view, textColumn.id, false) and #host.geometry == 1
		and not row.tableCells[2]:IsShown(), view .. " hides a column in the existing row")
	Check(model:SetVisible(view, textColumn.id, true) and #host.geometry == 2
		and row.tableCells[2].text.text == model:Cell(host.geometry[2].column, context), view .. " restores the column in the existing row")
	Check(providerRebuilds == 0 and model:GetLayout(view).sort.id == "name",
		view .. " visibility of unsorted columns keeps the provider and sort")

	local forceRebuild = modules.FriendsList.forceLayoutRebuild
	modules.FriendsList.forceLayoutRebuild = nil
	Check(model:SetVisible(view, "name", false) and model:GetLayout(view).sort == nil
		and providerRebuilds == 1 and not modules.FriendsList.forceLayoutRebuild,
		view .. " hiding the sort column restores base order without forcing a Friends provider rebuild")
	model:SetVisible(view, "name", true)
	modules.FriendsList.forceLayoutRebuild = forceRebuild

	if view == "friends" then
		local getName = modules.FriendsList.GetTableNameText
		modules.FriendsList.GetTableNameText = function(_, _, separateCharacter)
			return separateCharacter and "Account" or "Account " .. string.rep("LongCharacterName ", 12)
		end
		model:SetColumnWidth(view, "name", 120)
		model:SetVisible(view, "character", true)
		local shortHeight = row:GetHeight()
		Check(row.tableContext.name == "Account", "showing Character updates the existing Name cell")
		if host.extentTimer then host.extentTimer.callback() end
		providerRebuilds = 0
		model:SetVisible(view, "character", false)
		Check(providerRebuilds == 0 and row.tableContext.name:find("LongCharacterName", 1, true)
			and row:GetHeight() > shortHeight and host.extentTimer,
			"hiding Character restores the formatted name and refreshes its native extent without rebuilding")
		Check(model:EntryHeight(view, record) == row:GetHeight(), "native extent uses the updated name")
		model:ToggleSort(view, "name")
		providerRebuilds = 0
		model:SetVisible(view, "character", true)
		Check(providerRebuilds == 1 and model:GetLayout(view).sort.id == "name", "Character visibility re-evaluates the active name sort")
		model:ResetSort(view)
		model:SetVisible(view, "character", false)
		modules.FriendsList.GetTableNameText = getName
	end
	model:ResetSort(view)
	model:SetWrap(view, "name", false)
	model:SetWrap(view, textColumn.id, false)
	modules.FriendsList.RenderDisplay, recent.Refresh = previousRender, previousRefresh
	box:SetWidth(135)
	model:SetColumnWidth(view, "name", 155)
	model:SetColumnWidth(view, textColumn.id, 190)
	host.slider:SetScrollPercentage(0, true)
	Check(model:GetVisibleGamepadHeader(box) == host.headers[1] and not host.headers[2]:IsVisible(),
		view .. " starts with the next column outside the viewport")
	Check(model:GetAdjacentGamepadHeader(host.headers[1], 1) == host.headers[2] and host.headers[2]:IsVisible(),
		view .. " reveals the next column before targeting its header")
	Check(model:GetAdjacentGamepadHeader(host.headers[2], -1) == host.headers[1] and host.headers[1]:IsVisible(),
		view .. " controller navigation pans back to the prior header")
	local beforeMove = host.headers[2]
	local savedColumnID = beforeMove.column.id
	model:OpenGamepadHeaderMenu(beforeMove)
	menuItems[2]() -- Move the selected column left via its controller menu.
	Check(model:RestoreGamepadHeader(beforeMove, savedColumnID) == host.headers[1],
		view .. " restores the same column after reordering")
end

-- Exercise the actual UI owner of the opt-in style switch.
local stubUI = modules.FriendsUI
Load("Modules/FriendsUI.lua")
assert(loadfile(repo .. "/BetterFriendlist_DeferredViews/FriendsUIWindow.lua", "t", env))(
	"BetterFriendlist_DeferredViews", { BFL = BFL })
local realUI = modules.FriendsUI
local rendererPath = "BetterFriendlist_DeferredViews/FriendsUIRenderer.lua"
assert(load(Read(repo .. "/" .. rendererPath), "@" .. rendererPath, "t", env))("BetterFriendlist_DeferredViews", { BFL = BFL })
modules.FriendsUI = stubUI
local switchStyle, selectable = "modern", true
realUI.IsModernActive = function() return switchStyle == "modern" or switchStyle == "table" end
realUI.IsTableActive = function() return switchStyle == "table" end
realUI.IsTableStyleSelectable = function() return selectable end
local bar = New(); bar.MenuButton, bar.StyleSwitchButton = New(bar, "Button"), New(bar, "Button")
bar.StyleSwitchButton.Icon = New(bar.StyleSwitchButton, "Texture")
realUI.SetStyle = function(self, style) switchStyle = style; self:UpdateStyleSwitchButton(bar); return true end
saved.showInterfaceStyleSwitch = nil
realUI:UpdateStyleSwitchButton(bar)
Check(not bar.StyleSwitchButton:IsShown(), "style switch is hidden by default")
saved.showInterfaceStyleSwitch = true
realUI:UpdateStyleSwitchButton(bar)
Check(bar.StyleSwitchButton:IsShown() and bar.StyleSwitchButton.Icon.texture:find("table.blp", 1, true), "enabled Modern switch targets Table")
bar.StyleSwitchButton:GetScript("OnClick")(bar.StyleSwitchButton)
Check(switchStyle == "table" and bar.StyleSwitchButton.Icon.texture:find("layout.blp", 1, true), "switch enters Table and targets Modern next")
bar.StyleSwitchButton:GetScript("OnClick")(bar.StyleSwitchButton)
Check(switchStyle == "modern", "switch returns to Modern")
selectable = false; realUI:UpdateStyleSwitchButton(bar)
Check(not bar.StyleSwitchButton:IsShown(), "unsupported clients cannot display the style switch")
selectable, switchStyle = true, "legacy"; realUI:UpdateStyleSwitchButton(bar)
Check(not bar.StyleSwitchButton:IsShown(), "Legacy cannot display the Modern/Table switch")
-- The header must remeasure in both directions and respect the Classic entry point.
do
	local previousInitializer = BFL.FrameInitializer
	Load("UI/FrameInitializer.lua")
	local previousFrame, previousUI, previousStreamer = env.BetterFriendsFrame, modules.FriendsUI, BFL.StreamerMode
	local previousGetInfo, previousConnected = env.BNGetInfo, env.BNConnected
	local previousDB = env.BetterFriendlistDB
	env.BetterFriendlistDB = saved
	local connected, reads = true, 0
	env.BNConnected = function() return connected end
	env.BNGetInfo = function() reads = reads + 1; return 0, "Test#1234" end
	local private = false
	modules.StreamerMode = { IsActive = function() return private end }
	BFL.StreamerMode = modules.StreamerMode
	modules.FriendsUI = realUI
	local frame = New()
	local tagFrame = New(bar)
	tagFrame:SetWidth(350)
	tagFrame.Tag = New(tagFrame, "FontString")
	function tagFrame.Tag:GetUnboundedStringWidth()
		return #(self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") * 6
	end
	bar.CopyBattleTagButton = New(bar, "Button")
	bar.CopyBattleTagButton:SetSize(13, 13)
	bar.NativeCopyBattleTagButton = New(bar, "Button")
	function bar.CopyBattleTagButton:GetObjectType() return "Button" end
	function bar.NativeCopyBattleTagButton:GetObjectType() return "Button" end
	frame.FriendsTabHeader = { BattlenetFrame = tagFrame, StatusDropdown = New(bar, "Button") }
	frame.StreamerModeButton = New(bar, "Button")
	env.BetterFriendsFrame = frame
	realUI.root = { BattleNetBar = bar }
	realUI.ConstrainModernDropdownText = function() end
	local tag = tagFrame.Tag
	for _, style in ipairs({ "modern", "table" }) do
		switchStyle, private = style, false
		saved.showInterfaceStyleSwitch = true
		realUI:LayoutBattleTagActions()
		realUI:RefreshBattleTag()
		Check(tag:GetWidth() == 54 and bar.NativeCopyBattleTagButton:IsShown() and not bar.CopyBattleTagButton:IsShown(),
			style .. " restores the natural BattleTag width and native copy button")
		local readsBefore = reads
		private = true
		saved.streamerModeHeaderText = "twitch.tv/YourLongStreamChannel"
		realUI:RefreshBattleTag()
		Check(tag.text == saved.streamerModeHeaderText and tag:GetWidth() > 54,
			style .. " remeasures the longer replacement")
		Check(reads == readsBefore and not bar.NativeCopyBattleTagButton:IsShown() and not bar.CopyBattleTagButton:IsShown(),
			style .. " hides both copy paths without reading the raw BattleTag")
		tagFrame:SetWidth(230)
		tagFrame:GetScript("OnSizeChanged")(tagFrame)
		Check(tag:GetWidth() < tag:GetUnboundedStringWidth(), style .. " clamps the replacement as its header shrinks")
		private = false
		realUI:RefreshBattleTag()
		Check(tag:GetWidth() == 54 and bar.NativeCopyBattleTagButton:IsShown() and bar.CopyBattleTagButton.point[4] == 8,
			style .. " removes the stale width and restores the copy button beside the tag")
		tagFrame:SetWidth(350)
	end
	modules.FriendsUI = nil
	private, switchStyle = true, "legacy"
	tagFrame:SetWidth(160)
	BFL.FrameInitializer:RefreshBattleTag(frame, true)
	Check(tag.text == saved.streamerModeHeaderText and tag:GetWidth() == 152 and tag.point[4] == 0,
		"Classic/Legacy uses the replacement within the Battle.net bar")
	private = false
	BFL.FrameInitializer:RefreshBattleTag(frame, true)
	Check(tag.text:find("|cff416380", 1, true) and tag:GetWidth() == 54, "Classic/Legacy restores the formatted tag at its natural width")
	saved.showInterfaceStyleSwitch = false
	saved.streamerModeHeaderText = nil
	env.BetterFriendsFrame, modules.FriendsUI, BFL.StreamerMode = previousFrame, previousUI, previousStreamer
	modules.StreamerMode, BFL.FrameInitializer = nil, previousInitializer
	env.BNGetInfo, env.BNConnected, env.BetterFriendlistDB = previousGetInfo, previousConnected, previousDB
end

-- Use the production window entry point, tab render dispatcher, and root OnShow script.
do
	local function Between(path, start, finish)
		local text = Read(repo .. "/" .. path)
		local first = assert(text:find(start, 1, true))
		local last = assert(text:find(finish, first + 1, true))
		return text:sub(first, last - 1)
	end
	local friends = modules.FriendsList
	local priorFrame = env.BetterFriendsFrame
	modules.FriendsUI = realUI
	local scheduled, configured, rendered, sequence = {}, {}, 0, {}
	local configure, after = model.Configure, env.C_Timer.After
	local displayUpdates = 0
	env.C_Timer.After = function(delay, callback)
		Check(delay == 0, "Table opening is batched for the next frame")
		scheduled[#scheduled + 1] = callback
	end
	model.Configure = function(_, parent, view, box, scrollBar)
		configured[view] = (configured[view] or 0) + 1
		sequence[#sequence + 1] = view
		if view == "friends" then
			Check(parent == env.BetterFriendsFrame.ScrollFrame and box == parent.ScrollBox
				and scrollBar == env.BetterFriendsFrame.MinimalScrollBar, "Table configures the final Friends controls")
		end
	end
	local renderer = assert(load("local FriendsList = ...; local needsRenderOnShow = false;\n"
		.. Between("Modules/FriendsList.lua", "function FriendsList:RenderDisplay(", "-- Check if render is needed")
		.. "\nreturn function() return needsRenderOnShow end", "@FriendsList render", "t", env))(friends)
	friends.RenderDisplayRows = function() end
	friends.UpdateScrollBoxExtent = function() displayUpdates = displayUpdates + 1 end
	friends.UpdateFriendsList = function() end
	local render = friends.RenderDisplay
	friends.RenderDisplay = function(self, ...)
		rendered = rendered + 1
		sequence[#sequence + 1] = "render"
		return render(self, ...)
	end
	local xml = mainXML
	local tabSetup = assert(xml:find("PanelTemplates_SetNumTabs(self, 0)", 1, true))
	local onShow = assert(xml:sub(tabSetup):match("<OnShow>(.-)</OnShow>"))
	local showTabs = assert(load("local self = ...;\n" .. onShow, "@root OnShow", "t", env))
	local rendererSource = Read(repo .. "/BetterFriendlist_DeferredViews/FriendsUIRenderer.lua")
	local first = assert(rendererSource:find("function renderer.ApplyModernScrollBarGeometry(", 1, true))
	local last = assert(rendererSource:find("\nend", first, true))
	local layoutRenderer = {}
	assert(load("local renderer = ...; local MODERN_SCROLL_BOX_RIGHT_INSET = 18;\n"
		.. rendererSource:sub(first, last + 3), "@FriendsUI opening geometry", "t", env))(layoutRenderer)
	realUI.windowRenderer = layoutRenderer
	realUI.root, realUI.AnchorModernScrollBar, realUI.LayoutRequestsFrame = New(), function() end, function() end
	local updateDisplay = assert(load("local friends = ...; local function GetFriendsList() return friends end; local UpdateFriendsDisplay;\n"
		.. Between("BetterFriendlist.lua", "UpdateFriendsDisplay = function()", "local function IsBetterFriendsFrameVisible()")
		.. "\nreturn UpdateFriendsDisplay", "@BFL render dispatch", "t", env))(friends)
	assert(load("local UpdateFriendsDisplay = ...; local function ConfigureUIPanelAttributes() end; local function ClearTopTabSearchState() end;\n"
		.. Between("BetterFriendlist.lua", "local function ConfigureFriendsWindow(", "-- STORY MODE RAID TAB HANDLING")
		.. Between("BetterFriendlist.lua", "local function ConfigureOpenedFriendsFrame(", "-- Hide the friends frame"),
		"@BFL open window", "t", env))(updateDisplay)
	BFL.ForceRefreshFriendsList = function() end
	env.BetterFriendsFrame_UpdateRaidTabState = function() return false end
	env.PanelTemplates_GetSelectedTab = function(frame) return frame.selectedTab end
	env.PanelTemplates_SetTab = function(frame, tab) frame.selectedTab = tab end
	local frame = New()
	frame.ScrollFrame, frame.MinimalScrollBar, frame.FriendsTabHeader = New(), New(), New()
	frame.ScrollFrame.ScrollBox = New()
	frame.RecentAlliesFrame = New()
	frame.RecentAlliesFrame.ScrollBox, frame.RecentAlliesFrame.ScrollBar = New(), New()
	env.BetterFriendsFrame = frame
	local function RequestDisplay()
		updateDisplay()
		realUI:ApplyModernScrollBarGeometry()
	end
	env.BetterFriendsFrame_ShowTab = function(tab)
		frame.FriendsTabHeader.selectedTab = tab
		RequestDisplay()
	end
	env.BetterFriendsFrame_ShowBottomTab = function() RequestDisplay() end
	local show = frame.Show
	function frame:Show()
		local wasShown = self:IsShown()
		show(self)
		if not wasShown then showTabs(self) end
	end
	local function Open()
		env.ShowBetterFriendsFrame(1)
	end
	switchStyle = "table"
	frame:Hide()
	Open()
	Check(#scheduled == 1 and rendered == 0 and next(configured) == nil, "open and tab callbacks share a single pending Table refresh")
	render(friends, true)
	Check(displayUpdates == 0, "a direct friend-data render joins the pending opening refresh")
	frame.ScrollFrame.ScrollBox = New()
	realUI:ApplyModernScrollBarGeometry()
	table.remove(scheduled, 1)()
	Check(rendered == 1 and configured.friends == 1 and configured.recent_allies == 1
		and table.concat(sequence, ",") == "friends,recent_allies,render",
		"one configuration per Table host precedes one Friends render")
	RequestDisplay()
	Check(rendered == 2 and configured.friends == 2 and displayUpdates == 2 and #scheduled == 0,
		"updates outside opening run immediately")

	frame:Hide()
	frame:Show()
	frame.FriendsTabHeader.selectedTab = 2
	table.remove(scheduled, 1)()
	Check(configured.friends == 3 and renderer(), "dispatch uses the final top tab even for a direct frame show")

	frame:Hide()
	Open()
	frame:Hide()
	table.remove(scheduled, 1)()
	Check(configured.friends == 3 and renderer(), "closing before flush skips host layout and leaves the friends list dirty")

	local activeFriends, activeRecent = configured.friends, configured.recent_allies
	realUI:ApplyModernScrollBarGeometry("friends")
	Check(configured.friends == activeFriends + 1 and configured.recent_allies == activeRecent,
		"the Friends pass configures its own Table host")
	realUI:ApplyModernScrollBarGeometry("recent_allies")
	Check(configured.friends == activeFriends + 1 and configured.recent_allies == activeRecent + 1,
		"the first Recent Allies selection configures its Table host")

	switchStyle = "modern"
	local beforeRenders, beforeUpdates = rendered, displayUpdates
	BFL.ForceRefreshFriendsList = function() render(friends) end
	Open()
	Check(#scheduled == 0 and configured.friends > 3 and rendered == beforeRenders + 1 and displayUpdates == beforeUpdates + 1,
		"Modern opening paints once synchronously after tab callbacks, including a synchronous roster update")
	frame:Hide()
	BFL.ForceRefreshFriendsList = function() end
	beforeRenders = rendered
	env.ShowBetterFriendsFrame(1, 2)
	Check(frame.FriendsTabHeader.selectedTab == 2 and rendered == beforeRenders,
		"An explicit Contacts subtab skips the intermediate Friends render")
	for _, entry in ipairs({
		{ bottom = 1, top = 3, view = "RecruitAFriendFrame" },
		{ bottom = 3, view = "RaidFrame" },
		{ bottom = 4, view = "QuickJoinFrame" },
		{ bottom = 4, view = "RaidFrame", classic = true },
	}) do
		local wasClassic = BFL.IsClassic
		BFL.IsClassic = entry.classic
		frame:Hide()
		BFL.ForceRefreshFriendsList = function()
			Check(BFL.openingFriendsWindowView == entry.view, "The target view is known during the opening refresh")
		end
		env.ShowBetterFriendsFrame(entry.bottom, entry.top)
		Check(not BFL.openingFriendsWindowView, "The target view scope ends before later navigation")
		BFL.IsClassic = wasClassic
	end
	local opened = pcall(BFL.WithFriendsOpenDisplay, BFL, function() error("Tab setup error") end, "RaidFrame")
	Check(not opened and not BFL.deferringFriendsOpenDisplay and not BFL.openingFriendsWindowView,
		"A failed opening does not defer later friends refreshes or renders")

	local createRequests, refreshRequests, navigationUpdates = 0, 0, 0
	local oldGetFriendInviteCount, oldCreateDataProvider = env.GetFriendInviteCount, env.CreateDataProvider
	env.GetFriendInviteCount = function() return 1 end
	env.CreateDataProvider = function() return { Insert = function() end } end
	realUI.root.RequestsFrame = {
		ScrollBox = { SetDataProvider = function() refreshRequests = refreshRequests + 1 end },
		EmptyLabel = New(), RealIDWarning = New(),
	}
	realUI.InitializeRequestsScrollBox = function(self)
		if not self.requestsInitialized then createRequests = createRequests + 1; self.requestsInitialized = true end
	end
	realUI.IsModernActive = function() return true end
	realUI.NormalizeInvite = function() return { friendLevel = 1 } end
	realUI.IsRealIDInvite, realUI.ShouldStartRequestGlow = function() return false end, function() return false end
	realUI.RefreshNavigation = function() navigationUpdates = navigationUpdates + 1 end
	realUI.selectedSection = "friends"
	realUI:RefreshRequests(true)
	Check(createRequests == 0 and refreshRequests == 0 and navigationUpdates == 1,
		"a request event while viewing Friends still updates navigation without building the Requests view")
	realUI.selectedSection = "friend_requests"
	realUI:RefreshRequests(false)
	Check(createRequests == 1 and refreshRequests == 1, "the first Requests selection initializes and populates the view")
	realUI.selectedSection = "friends"
	realUI:RefreshRequests(true)
	Check(refreshRequests == 1, "request events leave the inactive Requests provider alone")
	realUI.selectedSection = "friend_requests"
	realUI:RefreshRequests(false)
	Check(createRequests == 1 and refreshRequests == 2, "the next visit refreshes the data and reuses the view")
	env.GetFriendInviteCount, env.CreateDataProvider = oldGetFriendInviteCount, oldCreateDataProvider

	local targetStyle = "table"
	realUI.appliedStyle = "modern"
	realUI.GetEffectiveStyle = function() return targetStyle end
	realUI.IsTableActive = function(self) return self.appliedStyle == "table" end
	realUI.GetSelectedSection = function() return "friends" end
	realUI.ApplyModernLayout = RequestDisplay
	realUI.SelectSection = function() RequestDisplay(); RequestDisplay() end
	realUI.RefreshRaidInfoFrameAnchor = function() end
	friends.ScheduleStyleRefresh = function(self)
		self.styleRefreshTimer = true
		env.C_Timer.After(0, function()
			self.styleRefreshTimer = nil
			self:RenderDisplay()
		end)
	end
	assert(load('local FriendsUI = ...; local STYLE_TABLE, STYLE_LEGACY, STYLE_MODERN = "table", "legacy", "modern";\n'
		.. 'local function IsModernStyle(style) return style ~= STYLE_LEGACY end;\n'
		.. Between("Modules/FriendsUI.lua", "function FriendsUI:ApplyEffectiveStyle(", "function FriendsUI:OnLegacyTabSelected("),
		"@FriendsUI style change", "t", env))(realUI)
	function BFL:LoadTableView() return modules.TableView end
	do
		local oldCombat, oldProtected = env.InCombatLockdown, frame.IsProtected
		local oldLayout, oldContent = realUI.ApplyModernLayout, realUI.ApplyModernContentLayout
		local previousSection = realUI.selectedSection
		local protected, layouts, contents = true, 0, 0
		env.InCombatLockdown = function() return true end
		frame.IsProtected = function() return protected end
		realUI.ApplyModernLayout = function() layouts = layouts + 1 end
		realUI.ApplyModernContentLayout = function(_, section)
			Check(section == "friends", "Initial combat geometry stays on Friends")
			contents = contents + 1
		end
		realUI.appliedStyle, realUI.selectedSection = nil, nil
		realUI:ApplyEffectiveStyle("show-style-change")
		Check(layouts == 0 and contents == 0 and realUI.pendingStyle == "table",
			"A protected window waits for combat to end")
		protected = false
		realUI:ApplyEffectiveStyle("show-style-change")
		Check(layouts == 1 and contents == 1 and realUI.pendingStyle == "table",
			"A first combat open anchors the Table and leaves the full style pass pending")
		realUI:ApplyEffectiveStyle("show-style-change")
		Check(layouts == 1 and contents == 1 and realUI.appliedStyle == "table",
			"Reopening in the same combat preserves the initialized Table")
		targetStyle = "modern"
		realUI:ApplyEffectiveStyle("setting")
		Check(layouts == 1 and contents == 1 and #scheduled == 0 and realUI.pendingStyle == "modern",
			"Combat does not switch styles, run the full tab selection or refresh the provider")
		env.InCombatLockdown, frame.IsProtected = oldCombat, oldProtected
		realUI.ApplyModernLayout, realUI.ApplyModernContentLayout = oldLayout, oldContent
		realUI.selectedSection = previousSection
	end
	for _, style in ipairs({ "table", "modern" }) do
		targetStyle, sequence = style, {}
		realUI:ApplyEffectiveStyle("test")
		Check(realUI.appliedStyle == style and not realUI.pendingStyle, "A full layout clears the deferred style")
		Check(#scheduled == 2 and #sequence == 0, "style layout and tab callbacks defer Configure and rendering")
		table.remove(scheduled, 1)()
		table.remove(scheduled, 1)()
		Check(table.concat(sequence, ",") == "friends,recent_allies,render",
			"switching to " .. style .. " configures each Table host once before rendering")
	end
	-- Exercise the cached production render against a stable provider with one dirty row.
	realUI.appliedStyle = "table"
	local cache = {
		{buttonType=1}, {buttonType=1}, {buttonType=2},
	}
	local clean, dirty, group = {elementData=cache[1]}, {elementData=cache[2]}, {elementData=cache[3]}
	local provider = {}
	local oldBox, oldReuse = friends.scrollBox, model.ReuseFriendRow
	friends.scrollBox = {
		GetDataProvider = function() return provider end,
		ForEachFrame = function(_, visit)
			visit(clean, cache[1]); visit(dirty, cache[2]); visit(group, cache[3])
		end,
	}
	local refreshed
	friends.UpdateFriendButton = function(_, row) assert(refreshed == nil); refreshed = row end
	friends.UpdateGroupHeaderButton = function() error("a clean group header was refreshed") end
	model.ReuseFriendRow = function(_, _, row) return row == clean end
	friends.forceLayoutRebuild = nil
	friends.tableRenderedDisplay = {list=cache, provider=provider, theme=realUI.currentTheme,
		fontVersion=friends.fontCacheVersion, tagsVersion=BFL.FriendTagsVersion}
	env.PanelTemplates_SetTab(frame.FriendsTabHeader, 1)
	assert(load("local FriendsList, cache = ...; local BUTTON_TYPE_FRIEND, BUTTON_TYPE_GROUP_HEADER, BUTTON_TYPE_INVITE, BUTTON_TYPE_INVITE_HEADER = 1, 2, 3, 4; local function BuildDisplayList() return cache, true end;\n"
		.. Read(repo .. "/BetterFriendlist_DeferredViews/FriendsListPresentation.lua"):match("(function FriendsList:RenderDisplayRows.*)"),
		"@cached Table reopening", "t", env))(friends, cache)
	Check(friends:RenderDisplay(false, true) and refreshed == dirty,
		"Table reopening updates only the dirty frame in a current cached provider")
	friends.scrollBox, model.ReuseFriendRow = oldBox, oldReuse

	friends.ScheduleStyleRefresh = nil
	env.BetterFriendsFrame, model.Configure, env.C_Timer.After = priorFrame, configure, after
	modules.FriendsUI = stubUI
end

do
	local previous, view = saved.tableLayouts, "friends"
	local friends = modules.FriendsList
	local oldFontCache, oldFontVersion = friends.fontCache, friends.fontCacheVersion
	friends.fontCache = { namePath = "TestFont", infoPath = "TestFont", nameSize = 18, infoSize = 18, infoOutline = "OUTLINE" }
	friends.fontCacheVersion = 910
	local sample = model:PreviewRecords(view)[1]
	local function Layout(size, wrap)
		model:SaveLayout(view, { columns = {
			{ id = "name", width = 160 },
			{ id = "character", width = 132 },
			{ id = "note", width = 150, wrap = wrap, fontSize = size },
		} })
	end
	Layout(18, true)
	local tall = model:GetRowHeight(view, sample, 440)
	Layout(10, true)
	local small = model:GetRowHeight(view, sample, 440)
	Check(tall > small and small >= model:RowHeight(), "a size-only edit shrinks the same wrapped note without crossing the base row height")
	Layout(24, false)
	Check(model:GetRowHeight(view, sample, 440) == 32, "an unwrapped size 24 column expands the row")
	model:SetVisible(view, "note", false)
	Check(model:GetRowHeight(view, sample, 440) == model:RowHeight(), "a hidden column does not set the row height")
	model:SetVisible(view, "note", true)
	model.editorView, model.editorID = view, "note"
	editor:Build(parent, {}, function() end)
	Check(editor.focusRows["table.fontSize"] ~= nil, "the table editor has a font size dropdown")
	editor.focusRows["table.fontSize"].choose(10)
	Check(model:Draft().fontSize == 10 and model:FindReadColumn(view, "note").fontSize == 24,
		"size-only changes remain in the draft before Apply")
	editor.focusRows["table.fontFlags"]:ChooseFlags("NONE")
	local swatch = editor.focusRows["table.fontColor"]
	local change, cancel = swatch.options.captureCallbacks()
	change(0.1, 0.3, 0.6, 0.8)
	local noteDraft = model:Draft()
	model.editorID = "name"
	local nameDraft = model:Draft()
	cancel()
	Check(not noteDraft.fontColor and not nameDraft.fontColor, "cancel after switching columns restores the original draft only")
	model.editorID = "note"
	swatch.options.captureCallbacks()(0.2, 0.4, 0.6, 0.8)
	Check(model:ApplyDraft(), "font-only changes apply")
	local note = model:FindReadColumn(view, "note")
	Check(note.fontSize == 10 and note.fontFlags == "NONE" and note.fontColor.a == 0.8,
		"the current layout stores independent size, flags and alpha")
	model:CreateColumn(true)
	local duplicate = model:EditorColumn()
	Check(duplicate.fontSize == note.fontSize and duplicate.fontColor ~= note.fontColor
		and duplicate.fontColor.a == note.fontColor.a, "a duplicate owns its own copy of the color")
	model.editorID = "note"
	local geometry = model:Geometry(view, 650)
	model:GetRowHeight(view, sample, 650, geometry)
	Check(geometry[1].font.size == 18 and geometry[2].font.size == 18 and geometry[3].font.size == 10
		and geometry[3].font.flags == "NONE", "the effective fonts are identical for geometry and cell drawing")
	model:SetVisible(view, duplicate.id, false)
	model:SetVisible(view, "note", true)
	editor:Build(parent, {}, function() end)
	swatch.options.resetCallback(swatch)
	Check(not model:Draft().fontColor, "right-click restores automatic color")
	local oldEdit = model:Draft()
	local lateChange = swatch.options.captureCallbacks()
	saved.tableLayouts = { version = 1 }
	lateChange(1, 0, 0, 1)
	Check(model:Draft() ~= oldEdit and not model:Draft().fontColor, "a late picker callback cannot write a replacement profile's draft")
	friends.fontCache = nil
	Layout(nil, true)
	model:GetRowHeight(view, sample, 440)
	Check(model.measureText.fontPath == nil, "the measuring FontString restores its native font when no role font is available")
	saved.tableLayouts = previous
	friends.fontCache, friends.fontCacheVersion = oldFontCache, oldFontVersion
end

Check(#contractErrors == 0, "no invalid native calls are hidden by pcall: " .. table.concat(contractErrors, "\n"))

-- Invalid calls must fail the test rather than being accepted by permissive stubs.
for _, bad in ipairs({
	function() New(nil, "Button"):SetNormalTexture(nil) end,
	function() New(nil, "Button"):SetHighlightTexture(nil) end,
	function() New(nil, "Frame"):SetText("not a button") end,
	function() New(nil, "Frame"):SetWidth(math.huge) end,
	function() New(nil, "Texture"):SetTexCoord(0, 1, 0) end,
	function() New(nil, "FontString"):SetTextColor(nil, 1, 1) end,
}) do Check(not pcall(bad), "native argument and receiver violations are rejected") end
Check(#contractErrors == 6, "invalid calls are rejected by native contracts before mock implementations run")
New(nil, "Texture"):SetTexture(nil) -- Texture clearing is valid; button clearing is not.
New():SetParent(nil) -- Releasing the detached preview is valid.
local missing = contracts:Uncovered(Read(repo .. "/BetterFriendlist_TableView/TableView.lua") .. Read(repo .. "/BetterFriendlist_Settings/Modules/TableSettings.lua"))
Check(missing == "", "all native Table/Settings widget methods are exercised: " .. missing)
local calls, methods = contracts:Stats()
io.write("[OK] Table loading: " .. checks .. " cold-start/lifecycle/API checks; " .. calls .. " widget calls across " .. methods .. " methods\n")
