local root = arg[1] or "."
local modules, events, timers = {}, {}, {}
local combat, reloads, registrations, releases = false, 0, 0, 0
local BFL = { IsMainline = true, L = {}, UI = { CONSTANTS = {} } }
function BFL:RegisterModule(name, module) modules[name] = module; return module end
BFL.RegisterExternalSkin = BFL.RegisterModule
function BFL:GetModule(name) return modules[name] end
function BFL:IsSecret() return false end
function BFL:GetThemeAccentColor() return 1, 1, 1 end
function BFL:RegisterEventCallback(event, callback, priority)
	events[event] = events[event] or {}
	table.insert(events[event], { callback = callback, priority = priority })
	table.sort(events[event], function(a, b) return a.priority < b.priority end)
end
local function fire(event, ...)
	for _, handler in ipairs(events[event] or {}) do handler.callback(...) end
end

BetterFriendlistDB = { theme = "msuf" }
StaticPopupDialogs = {}
function InCombatLockdown() return combat end
function ReloadUI() reloads = reloads + 1 end
function StaticPopup_Show(name) return StaticPopupDialogs[name] end
function wipe(value)
	for key in pairs(value) do value[key] = nil end
	return value
end
function hooksecurefunc(object, method, postHook)
	local original = object[method]
	object[method] = function(...) original(...); postHook(...) end
end
C_Timer = { NewTimer = function(_, callback)
	timers[#timers + 1] = callback
	return {}
end }
local function flush()
	local pending = timers
	timers = {}
	for _, callback in ipairs(pending) do callback() end
end
for _, path in ipairs({ "Modules/ThemeManager", "Modules/ThemePalette", "BetterFriendlist_ExternalSkins/Modules/MSUFSkin", "Modules/Settings", "Data/SkinColors" }) do
	assert(loadfile(root .. "/" .. path .. ".lua"))(path:match("^(BetterFriendlist_%w+)/") or "BetterFriendlist", BFL)
end
BFL.BUILTIN_SKIN_ADDON = "BetterFriendlist_BuiltinSkin"
function BFL:LoadOnDemandAddOn(name)
	assert(name == self.BUILTIN_SKIN_ADDON)
	for _, filename in ipairs({ "SkinEngine", "DarkTheme" }) do
		assert(loadfile(root .. "/" .. name .. "/Modules/" .. filename .. ".lua"))(name, { BFL = self })
	end
	return true
end
modules.DB = {
	Get = function(_, key, default)
		local value = BetterFriendlistDB[key]
		if value == nil then return default end
		return value
	end,
	Set = function(_, key, value) BetterFriendlistDB[key] = value end,
}
local skin, manager, settings = modules.MSUFSkin, modules.ThemeManager, modules.Settings
manager:Initialize()
skin:Initialize()
skin:OnPlayerLogin()
flush()
assert(BFL:GetEffectiveTheme() == "blizzard" and manager:GetStoredTheme() == "msuf")
assert(not manager:IsThemeAvailable("msuf") and not modules.SkinEngine, "Blizzard fallback leaves the built-in renderer unloaded")

local ready, enabled, accent = false, true, 0.2
local controlled = {}
local stateChanges = 0
local function applyControl(kind, target, options)
	assert(not combat)
	if target.declines then return false, "unsupported-control" end
	if target.deferred then return true, "deferred" end
	controlled[target] = { kind = kind, role = options.role, active = options.active == true }
	return true, "applied"
end
local scope = {
	SkinFrame = function(_, target, spec)
		if target.protected then return false, "protected-target" end
		target.role = spec.role
		return true, "applied"
	end,
	SkinButton = function(_, target, opts) return applyControl("button", target, opts) end,
	SkinTab = function(_, target, opts) return applyControl("tab", target, opts) end,
	SkinSearchBox = function(_, target, opts) return applyControl("search", target, opts) end,
	SkinWindowAction = function(_, target, kind, opts)
		assert(kind == "close")
		return applyControl(kind, target, opts)
	end,
	SetActive = function(_, target, active)
		assert(not combat)
		stateChanges = stateChanges + 1
		controlled[target].active = active
		return true, "applied"
	end,
	Release = function(_, target) target.released = true; controlled[target] = nil; return true, "released" end,
	ReleaseAll = function() releases = releases + 1; controlled = {}; return true, "released" end,
}
local api = {
	IsReady = function() return ready end,
	IsEnabled = function() return enabled end,
	OnAppearanceChanged = function() end,
	GetColor = function(_, token) return token == "accent" and accent or 0.1, 0.4, 0.7, 1 end,
	GetAppearanceSnapshot = function() return { shellOpacity = 0.6 } end,
	RegisterAddon = function(_, addon)
		assert(addon == "BetterFriendlist")
		registrations = registrations + 1
		return scope
	end,
}
MapkoSkin = { addonName = "MSUF_Suite_Skin", GetAPI = function(major, minor)
	assert(major == 2 and minor == 2)
	return api
end }
fire("ADDON_LOADED", "MSUF_Suite_Skin")
flush()
assert(not skin:IsAvailable() and registrations == 0)
ready = true
api:OnAppearanceChanged("ready")
api:OnAppearanceChanged("profile")
assert(#timers == 1, "Appearance notifications must be coalesced")
flush()
assert(skin:IsAvailable() and registrations == 1 and BFL:GetEffectiveTheme() == "msuf")
assert(manager:ThemeSelectionRequiresReload("msuf", "dark"))
assert(manager:ThemeSelectionRequiresReload("dark", "msuf") and not manager:CanPreviewTheme("msuf", "dark"))

local colors = {}
modules.ThemePalette:ApplyToColors(colors, {})
assert(colors.accent[1] == 0.2 and colors.panel[4] == 0.6)
accent = 0.8
api:OnAppearanceChanged("color", "accent")
flush()
modules.ThemePalette:ApplyToColors(colors, {})
assert(colors.accent[1] == 0.8)
local shell = {}
assert(skin:SkinBackdrop(shell, "shell") and shell.role == "shell")
assert(not skin:SkinBackdrop({ protected = true }, "shell"))

local engine = modules.SkinEngine
engine:Activate("msuf")
local function region()
	return {
		alpha = 1,
		GetAlpha = function(self) return self.alpha end,
		SetAlpha = function(self, value) self.alpha = value end,
	}
end
local function control(overrides)
	local frame = {
		GetName = function() return "BFLMSUFSmokeControl" end,
		IsProtected = function() return false end,
	}
	for key, value in pairs(overrides or {}) do frame[key] = value end
	return frame
end
local tab = control({ Background = region(), SelectedTexture = region(), HighlightTexture = region(), Icon = region() })
assert(engine:SkinMSUFControl(tab, "tab", false) and stateChanges == 1)
assert(controlled[tab].kind == "tab" and tab.Background.alpha == 0 and tab.Icon.alpha == 1)
assert(engine:SkinMSUFControl(tab, "tab", true) and controlled[tab].active and stateChanges == 2)
assert(engine:SkinMSUFControl(tab, "tab", true) and stateChanges == 2, "Unchanged selection should avoid MapkoSkin writes")
local nav = control({ selection = region(), legacySelection = region(), marker = region() })
assert(engine:SkinMSUFControl(nav, "navigation", true) and controlled[nav].role == "navigation")
assert(nav.selection.alpha == 0 and nav.marker.alpha == 0)
local search = control({ searchIcon = region() })
engine:SkinEditBox(search)
assert(controlled[search].kind == "search" and search.searchIcon.alpha == 1)
local nativeActionArt = region()
local action = control({
	BFL_DarkIcon = region(), BFL_DarkIconButtonSkinned = true,
	GetNormalTexture = function() return nativeActionArt end,
})
engine:SetTextureAlpha(action, nativeActionArt, 0)
engine:SkinCloseButton(action)
assert(controlled[action].kind == "close" and action.BFL_DarkIcon.alpha == 0 and nativeActionArt.alpha == 1)
local button = control({ Text = {}, NormalTexture = region(), SetupMenu = function() end })
engine:SkinButton(button, { action = true, primary = true })
assert(controlled[button].role == "buttonPrimary" and button.NormalTexture.alpha == 1)
local menu = control({
	BFL_MSUFMenuButton = true, NormalTexture = region(), Icon = region(),
	SetupMenu = function() end,
})
engine:SkinButton(menu, { action = true })
assert(controlled[menu].role == "button" and menu.NormalTexture.alpha == 0 and menu.Icon.alpha == 1)
local settingsAction = control({ BFL_SettingsActionButton = true, Text = {}, SetupMenu = function() end })
assert(not engine:IsDropdownControl(settingsAction))
engine:SkinButton(settingsAction)
assert(controlled[settingsAction].kind == "button")
assert(not engine:SkinMSUFControl(control({ IsProtected = function() return true end }), "button"))
local declined = control({ declines = true, Background = region() })
assert(not engine:SkinMSUFControl(declined, "tab", false) and declined.Background.alpha == 1)
local queued = control({ deferred = true, Background = region() })
assert(not engine:SkinMSUFControl(queued, "tab", true) and queued.released and queued.Background.alpha == 1)
combat = true
assert(engine:SkinMSUFControl(tab, "tab", false) and stateChanges == 2)
assert(engine:SkinMSUFControl(tab, "tab", true) and stateChanges == 2)
local openedInCombat = control({ Background = region() })
assert(not engine:SkinMSUFControl(openedInCombat, "tab", true))
assert(openedInCombat.Background.alpha == 1 and not controlled[openedInCombat])
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(controlled[tab].active and stateChanges == 2 and controlled[openedInCombat].active)
assert(openedInCombat.Background.alpha == 0)

combat, enabled = true, false
api:OnAppearanceChanged("adapter", "master")
flush()
assert(BFL:GetEffectiveTheme() == "blizzard" and BetterFriendlistDB.theme == "msuf" and releases == 0)
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(releases == 1 and not skin:IsAvailable())
assert(not skin:OwnsControl(tab) and not controlled[tab])
engine:Deactivate()
assert(tab.Background.alpha == 1 and nav.marker.alpha == 1 and action.BFL_DarkIcon.alpha == 1)
assert(menu.NormalTexture.alpha == 1 and menu.Icon.alpha == 1)
settings:OnThemeChanged("msuf")
assert(not StaticPopupDialogs.BFL_EXTERNAL_THEME_RELOAD and BetterFriendlistDB.theme == "msuf")
enabled = true
api:OnAppearanceChanged("adapter", "master")
flush()
assert(BFL:GetEffectiveTheme() == "msuf" and registrations == 1)

settings:OnThemeChanged("custom")
local dialog = assert(StaticPopupDialogs.BFL_EXTERNAL_THEME_RELOAD)
dialog.OnCancel()
assert(BetterFriendlistDB.theme == "msuf" and reloads == 0)
dialog.OnAccept()
assert(BetterFriendlistDB.theme == "custom" and reloads == 1)
settings:OnThemeChanged("msuf")
assert(BetterFriendlistDB.theme == "custom")
StaticPopupDialogs.BFL_EXTERNAL_THEME_RELOAD.OnAccept()
assert(BetterFriendlistDB.theme == "msuf" and reloads == 2)

api.minor = 4
skin.capabilities = { captionActions = true, directionalWindowActions = true }
local registeredEnabled = true
scope.IsEnabled = function() return registeredEnabled end
scope.GetTargetStatus = function(_, target)
	if target.deferred then return "deferred" end
	return controlled[target] and "applied" or "unknown-target"
end
scope.SkinWindowAction = function(_, target, kind, options)
	target.windowActionAppearance = options.appearance
	if not applyControl(kind, target, options) then return false, "unsupported-control" end
	controlled[target].direction = options.direction
	return true, "applied"
end
scope.SkinDropdown = function(_, target, options)
	assert(options.trigger == target.Button)
	assert(options.arrow == target.BFL_MSUFDropdownArrow)
	return applyControl("dropdown", target, options)
end
for method, kind in pairs({ SkinCheckButton = "check", SkinSlider = "slider", SkinScrollBar = "scrollbar" }) do
	scope[method] = function(_, target, options) return applyControl(kind, target, options) end
end
engine:Activate("msuf")
local apiTab = control()
assert(engine:SkinMSUFControl(apiTab, "tab", false) and controlled[apiTab].active == false and stateChanges == 2)
local dockToggle = control({ Icon = region() })
assert(engine:SkinMSUFControl(dockToggle, "expand", nil, "left"))
assert(controlled[dockToggle].direction == "left")
assert(engine:SkinMSUFControl(dockToggle, "collapse", nil, "right"))
assert(controlled[dockToggle].kind == "collapse" and controlled[dockToggle].direction == "right")
local caption = control()
engine:SkinCloseButton(caption)
assert(controlled[caption].kind == "close")
local glyph = { SetPoint = function() end, SetSize = function() end, SetTexture = function() end,
	Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end }
WowStyle1FilterDropdownMixin = { OnLoad = function() end }
local dropdown = control({
	SetupMenu = function() end, Text = {}, Button = {}, OnLoad = WowStyle1FilterDropdownMixin.OnLoad,
	CreateTexture = function() return glyph end,
})
engine:SkinDropdown(dropdown)
assert(engine:IsMSUFControl(dropdown, "dropdown") and glyph.shown)
local check = control()
combat = true
engine:SkinCheckButton(check)
assert(skin:IsWidgetPending(check) and not engine:IsMSUFControl(check) and not check.BFL_DarkSkin)
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(engine:IsMSUFControl(check, "check"))
local slider = control()
engine:SkinSlider(slider)
assert(engine:IsMSUFControl(slider, "slider"))
local scrollBar = control()
assert(engine:SkinMSUFControl(scrollBar, "scrollbar"))
local request = control({ deferred = true })
assert(not engine:SkinMSUFControl(request, "check") and request.released)

local function AddCaptionGeometry(button)
	function button:GetNumPoints() return self.point and 1 or 0 end
	function button:GetPoint() return table.unpack(self.point) end
	function button:ClearAllPoints() self.point = nil end
	function button:SetPoint(...) self.point = { ... } end
	function button:GetSize() return self.width or 34, self.height or 34 end
	function button:SetSize(width, height) self.width, self.height = width, height end
	function button:GetEffectiveScale() return self.scale or 1 end
end
local lock = control({
	Icon = { SetTexture = function() end, SetVertexColor = function() end },
	SetShown = function(self, shown) self.shown = shown end,
})
AddCaptionGeometry(caption)
AddCaptionGeometry(lock)
local window = control({ CloseButton = caption, WindowLockButton = lock })
scope.RegisterWindow = function(_, target, options)
	assert(target == window and options.closeButton == caption and options.minimize and not options.maximize)
	return applyControl("window", target, options)
end
modules.FriendsUI = { IsModernActive = function() return true end }
skin:RefreshMainWindow(window)
assert(controlled[window].kind == "window")
assert(caption.width == 22 and caption.height == 22 and lock.point[4] == -26)
BetterFriendlistDB.useUIPanelSystem = true
skin:RefreshMainWindow(window)
assert(not controlled[window] and window.released and lock.point[4] == -3)
local auxiliaryClose = control()
AddCaptionGeometry(auxiliaryClose)
engine:SkinCloseButton(auxiliaryClose)
assert(auxiliaryClose.width == 22 and auxiliaryClose.height == 22, "An auxiliary window uses the same compact caption")
assert(auxiliaryClose.windowActionAppearance == "caption")
local settingsClose = control()
AddCaptionGeometry(settingsClose)
BetterFriendlistSettingsFrame = { CloseButton = settingsClose }
BFL.MainFrame = window
settingsClose.scale = 1.25
engine:SkinCloseButton(settingsClose)
assert(engine:IsMSUFControl(settingsClose, "close") and settingsClose.windowActionAppearance == "caption")
assert(math.abs(settingsClose.width * settingsClose.scale - caption.width) < 0.001)
assert(math.abs(settingsClose.height * settingsClose.scale - caption.height) < 0.001)
assert(settingsClose.point[2] == BetterFriendlistSettingsFrame
	and settingsClose.point[4] == caption.point[4] / settingsClose.scale
	and math.abs(settingsClose.point[5] - caption.point[5] / settingsClose.scale) < 0.001)
combat, settingsClose.scale = true, 1
skin:LayoutSettingsCaption(BetterFriendlistSettingsFrame)
assert(skin.settingsCaptionPending and settingsClose.width < caption.width)
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(not skin.settingsCaptionPending and settingsClose.width == caption.width)
BetterFriendlistSettingsFrame = nil
registeredEnabled = false
api:OnAppearanceChanged("addonSkins", "registered")
flush()
assert(BFL:GetEffectiveTheme() == "blizzard" and not controlled[check] and BetterFriendlistDB.theme == "msuf")
engine:Deactivate()
assert(glyph.shown == false, "The Blizzard dropdown must restore its native arrow")
assert(auxiliaryClose.width == 34 and auxiliaryClose.height == 34, "Theme cleanup restores the native close size")
assert(settingsClose.width == 34 and settingsClose.height == 34 and settingsClose.point == nil)
registeredEnabled = true
api:OnAppearanceChanged("addonSkins", "registered")
flush()
assert(BFL:GetEffectiveTheme() == "msuf")

api.minor = 5
skin.capabilities.windowGeometry = true
skin.capabilities.standardWidgetArtwork = true
skin.capabilities.menuDescriptionStyling = true
assert(not skin:NeedsFilterDropdownArrow())
engine:Activate("msuf")
local nativeFilter = control({
	SetupMenu = function() end, Text = {}, OnLoad = WowStyle1FilterDropdownMixin.OnLoad,
	CreateTexture = function() error("MapkoSkin 2.5 supplies the filter arrow") end,
})
engine:SkinDropdown(nativeFilter)
assert(engine:IsMSUFControl(nativeFilter, "dropdown"))

local fitted = false
local geometryWrites = {}
scope.GetWindowState = function(_, target)
	assert(target == window)
	return { fitted = fitted, minimized = false }
end
scope.RestoreWindowGeometry = function(_, target)
	assert(target == window)
	if combat then return false, "combat" end
	geometryWrites[#geometryWrites + 1] = "restore"
	fitted = false
	return true, "restored"
end
scope.RegisterWindow = function(_, target, options)
	assert(target == window and options.minimize and options.maximize and options.showOnRelease == false)
	return applyControl("window", target, options)
end
BetterFriendlistDB.useUIPanelSystem = false
skin:RefreshMainWindow(window)
assert(controlled[window].kind == "window" and lock.point[4] == -49)
local registerWindow = scope.RegisterWindow
scope.RegisterWindow = function() return true, "suspended" end
scope:Release(window)
skin:RefreshMainWindow(window)
assert(lock.point[4] == -3, "Disabled Suite window controls should not reserve caption space")
scope.RegisterWindow = registerWindow
scope:Release(window)
skin:RefreshMainWindow(window)
assert(lock.point[4] == -49)

assert(loadfile(root .. "/Modules/FrameSettings.lua"))("BetterFriendlist", BFL)
local frameSettings = modules.FrameSettings
local savedPosition = { point = "TOPLEFT", x = 25, y = -40 }
frameSettings.db = { windowScale = 1, mainFrameSize = {}, mainFramePosition = { Shared = savedPosition } }
modules.FriendsUI.GetLayoutKey = function() return "RetailModern" end
BFL.MainFrame = window
UIParent = {
	GetEffectiveScale = function() return 1 end,
	GetWidth = function() return 1600 end,
	GetHeight = function() return 900 end,
}
function window:GetWidth() return 410 end
function window:GetHeight() return 675 end
function window:SetClampedToScreen() end
function window:GetPoint() error("Temporary fitted anchors cannot reach the saved position") end
function window:SetSize(width, height)
	assert(not fitted and width == 510 and height == 675)
	geometryWrites[#geometryWrites + 1] = "size"
end
function window:GetScale() return 1 end
function window:SetScale(scale)
	assert(not fitted and scale == 1.25)
	geometryWrites[#geometryWrites + 1] = "scale"
end

fitted = true
frameSettings:SavePosition()
frameSettings:ApplyPosition()
frameSettings:ApplyClamping()
assert(frameSettings.db.mainFramePosition.Shared == savedPosition and #geometryWrites == 0)
frameSettings:ApplyScale(1.25)
assert(table.concat(geometryWrites, ",") == "restore,scale")
combat, fitted = true, true
frameSettings:ApplySize(510)
assert(frameSettings.sizeAfterCombat and fitted and frameSettings.db.mainFrameSize.RetailModern.width == 510)
assert(not frameSettings:PrepareMainWindowGeometry(window), "Dragging must wait until the fitted geometry can be restored")
combat = false
frameSettings:ApplySize()
assert(not frameSettings.sizeAfterCombat and table.concat(geometryWrites, ",") == "restore,scale,restore,size")

SlashCmdList = {}
assert(loadfile(root .. "/Utils/ClassicCompat.lua"))("BetterFriendlist", BFL)
local menuRoot = {}
local styledCount = 0
local fontWasPreserved
scope.SkinMenuDescription = function(_, description, options)
	assert(description == menuRoot and description.populated)
	fontWasPreserved = options and options.preserveFont
	styledCount = styledCount + 1
	return true, "registered"
end
local seenMixin
MenuUtil = { CreateContextMenu = function(owner, generator)
	seenMixin = owner.menuMixin
	generator(owner, menuRoot, "payload")
	return menuRoot
end }
local function PopulateMenu(owner, description, payload)
	assert(owner == window and payload == "payload")
	description.populated = true
end
assert(BFL.CreateContextMenu(window, PopulateMenu) == menuRoot and styledCount == 1)
combat = true
assert(BFL.CreateContextMenu(window, PopulateMenu) == menuRoot and styledCount == 1)
combat = false
BFL.SkinOwnedMenu(menuRoot)
assert(styledCount == 2)

local dropdownMenu = { SetupMenu = function(self, generate) self.generate = generate end }
local options = {
	populateRootDescription = function(description) description.populated = true end,
	getItemFontObject = function() end,
	preserveMenuFonts = true,
}
BFL.InitializeDropdown(dropdownMenu, options)
dropdownMenu:generate(menuRoot)
assert(styledCount == 2, "Font samples keep their per-item font")
options.preserveMenuFonts = false
dropdownMenu:generate(menuRoot)
assert(styledCount == 3, "Ordinary Settings choices use the native menu skin")

api.minor = 6
skin.capabilities.windowFitBounds = true
skin.capabilities.menuDescriptionFontOptions = true
skin.capabilities.menuSurface = true
options.preserveMenuFonts = true
dropdownMenu:generate(menuRoot)
assert(styledCount == 4 and fontWasPreserved, "API 2.6 styles the samples without replacing their fonts")
options.preserveMenuFonts = false
dropdownMenu:generate(menuRoot)
assert(styledCount == 5 and not fontWasPreserved)

local defaultMenu, defaultContext, customMenu = {}, {}, {}
MenuVariants = {
	GetDefaultMenuMixin = function() return defaultMenu end,
	GetDefaultContextMenuMixin = function() return defaultContext end,
}
scope.CreateMenuMixin = function(_, base)
	assert(not combat and not base.base)
	return { base = base }
end
assert(BFL.CreateContextMenu(window, PopulateMenu) == menuRoot)
assert(seenMixin.base == defaultContext and window.menuMixin == nil)
assert(not pcall(BFL.CreateContextMenu, window, function() error("menu generator failed") end))
assert(window.menuMixin == nil, "A failed menu must restore the owner's original renderer")
local foreign = control({ GetName = function() return "BlizzardMenuOwner" end })
BFL.CreateContextMenu(foreign, function() end)
assert(not seenMixin and foreign.menuMixin == nil)

local generateCount = 0
local visualDropdown = control({
	SetupMenu = function(self, generate) self.generate = generate; self:GenerateMenu() end,
	IsShown = function() return true end,
	GenerateMenu = function(self)
		generateCount = generateCount + 1
		self:generate(menuRoot)
	end,
	menuMixin = customMenu,
})
BFL.InitializeDropdown(visualDropdown, options)
assert(visualDropdown.menuMixin.base == customMenu and generateCount == 1)
combat = true
BFL.InitializeDropdown(visualDropdown, options)
assert(visualDropdown.menuMixin.base == customMenu and generateCount == 2, "Combat must leave the active renderer in place")
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(visualDropdown.menuMixin.base == customMenu and generateCount == 2)

local side = "right"
modules.FriendsUI.GetSideTabFitInset = function() return 38 end
modules.FriendsUI.GetSideTabPosition = function() return side end
local fitInsets
scope.RegisterWindow = function(self, target, windowOptions)
	fitInsets = windowOptions.fitInsets
	return registerWindow(self, target, windowOptions)
end
skin:RefreshMainWindow(window)
assert(fitInsets.right == 38 and not fitInsets.left)
fitted, side = true, "left"
skin:RefreshMainWindow(window)
assert(not fitted and fitInsets.left == 38 and not fitInsets.right)


BetterFriendlistDB.theme = "blizzard"
BetterFriendlistDB.themeManuallySelected = false
assert(BFL:GetEffectiveTheme() == "msuf" and manager:GetStoredTheme() == "blizzard")
registeredEnabled = false
api:OnAppearanceChanged("addonSkins", "registered")
flush()
assert(BFL:GetEffectiveTheme() == "blizzard" and BetterFriendlistDB.themeManuallySelected == false)
assert(visualDropdown.menuMixin == customMenu and generateCount == 3, "Theme fallback restores and regenerates the cached menu")
registeredEnabled = true
api:OnAppearanceChanged("addonSkins", "registered")
flush()
assert(BFL:GetEffectiveTheme() == "msuf")
assert(visualDropdown.menuMixin.base == customMenu and generateCount == 4)
settings:OnThemeChanged("blizzard")
local defaultDialog = assert(StaticPopupDialogs.BFL_EXTERNAL_THEME_RELOAD)
defaultDialog.OnCancel()
assert(BFL:GetEffectiveTheme() == "msuf" and BetterFriendlistDB.themeManuallySelected == false)
defaultDialog.OnAccept()
assert(BFL:GetEffectiveTheme() == "blizzard" and BetterFriendlistDB.themeManuallySelected == true)
registeredEnabled = false
api:OnAppearanceChanged("addonSkins", "registered")
flush()
registeredEnabled = true
api:OnAppearanceChanged("addonSkins", "registered")
flush()
assert(BFL:GetEffectiveTheme() == "blizzard")
BetterFriendlistDB.theme, BetterFriendlistDB.themeManuallySelected = "dark", false
assert(BFL:GetEffectiveTheme() == "dark", "Existing non-Blizzard theme preferences are kept")

BFL.IsMainline = false
manager:InvalidateEffectiveTheme()
BetterFriendlistDB.theme = "blizzard"
assert(BFL:GetEffectiveTheme() == "blizzard", "The automatic theme is Mainline-only")
events.ADDON_LOADED = nil
skin:Initialize()
skin:OnPlayerLogin()
assert(not events.ADDON_LOADED and #timers == 0, "Classic must remain independent of MSUF")
io.write("[OK] MSUF API 2.3 to 2.6, caption sizing, combat recovery, window insets, font samples, menu surfaces and theme fallback\n")
