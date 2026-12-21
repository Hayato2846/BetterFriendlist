local _, BFL = ...
-- MSUF keys the integration and titles the window by this name, so keep the main addon's, not the companion's.
local ADDON_NAME = "BetterFriendlist"
local MSUFSkin = BFL:RegisterExternalSkin("MSUFSkin", {})
local CAPTION_SIZE = 22

local PROVIDER = "MSUF_Suite_Skin"
local PALETTE_TOKENS = {
	panel = "background", popup = "popup", panelSoft = "surface",
	tab = "surface", tabHover = "hover",
	control = "buttonFill", controlHover = "hover", controlDown = "active", controlDisabled = "input",
	inset = "ink", scrollTrack = "ink", sliderTrack = "input",
	sliderThumb = "accent", scrollThumb = "muted", scrollThumbHover = "accentBright", scrollThumbDown = "accent",
	border = "rim", borderSoft = "borderSoft", borderMuted = "borderSoft",
	controlBorder = "buttonBorder", controlBorderHover = "accent", controlBorderDisabled = "borderSoft",
	divider = "borderSoft", icon = "accent", iconHover = "accentBright", iconDown = "accentAlt",
	accent = "accent", accentSoft = "accent", accentState = "active", gold = "accent",
	rowHover = "hover", rowDown = "active", text = "text", disabledText = "disabled",
}
local OPACITY_KEYS = {
	panel = "shellOpacity", popup = "shellOpacity", panelSoft = "panelOpacity",
	inset = "panelOpacity", control = "controlOpacity", border = "borderOpacity",
	controlBorder = "borderOpacity", borderSoft = "borderOpacity",
}
local PALETTE_DOMAINS = { ready = true, profile = true, color = true, theme = true, appearance = true }
local CONTROL_STYLES = {
	button = { method = "SkinButton", role = "button" },
	menu = { method = "SkinButton", role = "button" },
	primary = { method = "SkinButton", role = "buttonPrimary" },
	tab = { method = "SkinTab", role = "navigation", activeRole = "navigationActive" },
	navigation = { method = "SkinButton", role = "navigation", activeRole = "button", listItem = true },
	search = { method = "SkinSearchBox", role = "input" },
	close = { method = "SkinWindowAction", action = "close" },
	expand = { method = "SkinWindowAction", action = "expand", capability = "directionalWindowActions" },
	collapse = { method = "SkinWindowAction", action = "collapse", capability = "directionalWindowActions" },
	dropdown = { method = "SkinDropdown" },
	check = { method = "SkinCheckButton" },
	slider = { method = "SkinSlider" },
	scrollbar = { method = "SkinScrollBar" },
}
local WIDGET_RETRIES = {
	dropdown = "SkinDropdown", check = "SkinCheckButton",
	slider = "SkinSlider", scrollbar = "SkinScrollBar",
}

local function Call(object, method, ...)
	local callback = object and object[method]
	if type(callback) ~= "function" then return nil end
	local ok, a, b, c, d = pcall(callback, object, ...)
	if ok then return a, b, c, d end
end

local function ColorComponent(value)
	return type(value) == "number" and value >= 0 and value <= 1
end

function MSUFSkin:IsAvailable()
	return self.available == true
end

function MSUFSkin:Connect()
	if self.api then return end
	local provider = _G.MapkoSkin
	if type(provider) ~= "table" or provider.addonName ~= PROVIDER or provider.migrationOnly
		or type(provider.GetAPI) ~= "function" then return end
	local ok, api = pcall(provider.GetAPI, 2, 2)
	if not ok or type(api) ~= "table" or type(api.OnAppearanceChanged) ~= "function" then return end
	self.api = api
	self.capabilities = Call(api, "GetCapabilities") or {}
	hooksecurefunc(api, "OnAppearanceChanged", function(_, domain, key)
		if PALETTE_DOMAINS[domain] or domain == "windowControls" or domain == "windowAction"
			or (domain == "adapter" and key == "master") or (domain == "addonSkins" and key == "registered") then
			self:ScheduleUpdate()
		end
	end)
end

function MSUFSkin:UpdatePalette()
	local appearance = Call(self.api, "GetAppearanceSnapshot")
	local palette = {}
	for key, token in pairs(PALETTE_TOKENS) do
		local r, g, b, a = Call(self.api, "GetColor", token)
		if ColorComponent(r) and ColorComponent(g) and ColorComponent(b) then
			local opacityKey = OPACITY_KEYS[key]
			local opacity = type(appearance) == "table" and opacityKey and appearance[opacityKey]
			palette[key] = { r, g, b, (ColorComponent(a) and a or 1) * (ColorComponent(opacity) and opacity or 1) }
		end
	end
	self.palette = palette
end

function MSUFSkin:Update()
	self:Connect()
	local enabled = Call(self.api, "IsReady") == true and Call(self.api, "IsEnabled") == true
	if enabled and not self.scope then
		self.scope = Call(self.api, "RegisterAddon", ADDON_NAME, { integrationVersion = 1 })
	end
	local available = enabled and self.scope ~= nil
		and (type(self.scope.IsEnabled) ~= "function" or Call(self.scope, "IsEnabled") == true)
	local changed = self:IsAvailable() ~= available
	self.available = available
	local manager = BFL:GetModule("ThemeManager")
	local selected = manager:GetPreferredTheme() == "msuf"
	if available and selected then self:UpdatePalette() end
	if changed then self.refreshOptions = true end
	if changed or selected then
		if InCombatLockdown and InCombatLockdown() then
			manager:DeferThemeApply("msuf-appearance")
		else
			manager:ApplyCurrentTheme("msuf-appearance")
		end
	end
end

function MSUFSkin:ScheduleUpdate()
	if self.updateTimer then return end
	self.updateTimer = C_Timer.NewTimer(0, function()
		self.updateTimer = nil
		self:Update()
	end)
end

function MSUFSkin:Initialize()
	if not BFL.IsMainline then return end
	BFL:RegisterEventCallback("ADDON_LOADED", function(name)
		if name == PROVIDER then self:ScheduleUpdate() end
	end, 80)
	BFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", function()
		local pending = self.pendingControls
		self.pendingControls = nil
		local engine = pending and BFL:GetModule("SkinEngine")
		if engine then
			for control, request in pairs(pending) do
				local retry = WIDGET_RETRIES[request.kind]
				if retry then
					engine[retry](engine, control)
				else
					engine:SkinMSUFControl(control, request.kind, request.active, request.direction)
				end
			end
		end
		if self.settingsCaptionPending then self:LayoutSettingsCaption(_G.BetterFriendlistSettingsFrame) end
		if self.menuSurfacePending then self:RefreshMenuDropdowns() end
		if self.mainWindowPending then self:ScheduleUpdate() end
	end, 85)
end

function MSUFSkin:OnPlayerLogin()
	if BFL.IsMainline then self:ScheduleUpdate() end
end

function MSUFSkin:RefreshThemeOptions()
	self:RefreshMenuDropdowns()
	if not self.refreshOptions then return end
	self.refreshOptions = nil
	local settings = BFL:GetModule("Settings")
	if settings and settings.RefreshThemeTab then settings:RefreshThemeTab() end
	local onboarding = BFL:GetModule("AppearanceOnboarding")
	if onboarding and onboarding.active then
		onboarding:RebuildThemeCards()
		onboarding:RefreshStep()
	end
end

function MSUFSkin:ApplyPalette(colors)
	if not self:IsAvailable() then return end
	if not self.palette then self:UpdatePalette() end
	for key, color in pairs(self.palette) do
		local alpha = color[4]
		if colors[key] and (key == "accentSoft" or key == "accentState" or key == "rowHover" or key == "rowDown") then
			alpha = math.min(alpha, colors[key][4])
		end
		colors[key] = { color[1], color[2], color[3], alpha }
	end
end

function MSUFSkin:SkinBackdrop(backdrop, role)
	local surfaces = self.surfaces
	local previousRole = surfaces and surfaces[backdrop]
	if not role then
		if previousRole and Call(self.scope, "Release", backdrop) then surfaces[backdrop] = nil end
		return false
	end
	if previousRole == role then return true end
	if not self:IsAvailable() or (InCombatLockdown and InCombatLockdown()) then return false end
	local ok, result = Call(self.scope, "SkinFrame", backdrop, { role = role, motion = false })
	if ok and result == "applied" then
		if not surfaces then
			surfaces = setmetatable({}, { __mode = "k" })
			self.surfaces = surfaces
		end
		surfaces[backdrop] = role
		return true
	end
	return false
end

function MSUFSkin:OwnsControl(control, kind)
	local entry = self.controls and self.controls[control]
	return entry ~= nil and (kind == nil or entry.kind == kind)
end

function MSUFSkin:ReleaseControl(control, kind)
	if not self:OwnsControl(control, kind) then return true end
	local ok, result = Call(self.scope, "Release", control)
	if (ok and result == "released") or result == "unknown-target" then
		self.controls[control] = nil
		return true
	end
	return false
end

function MSUFSkin:IsWidgetPending(control)
	local request = self.pendingControls and self.pendingControls[control]
	return request and WIDGET_RETRIES[request.kind] ~= nil
end

function MSUFSkin:GetMenuStyle()
	if self:IsAvailable() then return Call(self.scope, "GetMenuStyle") end
end

function MSUFSkin:NeedsFilterDropdownArrow()
	return self:IsAvailable() and type(self.scope.SkinDropdown) == "function"
		and not self.capabilities.standardWidgetArtwork
end

function MSUFSkin:CanSkinMenuDescriptions()
	return self:IsAvailable() and self.capabilities.menuDescriptionStyling == true
		and type(self.scope.SkinMenuDescription) == "function" and BFL:GetEffectiveTheme() == "msuf"
		and not (InCombatLockdown and InCombatLockdown())
end

function MSUFSkin:SkinMenuDescription(description, preserveFont)
	if not self:CanSkinMenuDescriptions() then return end
	if preserveFont and not self.capabilities.menuDescriptionFontOptions then return end
	local options = preserveFont and { preserveFont = true } or nil
	if Call(self.scope, "SkinMenuDescription", description, options) == true then
		self.hasMenuDescriptions = true
	end
end

function MSUFSkin:IsOwnedMenuAnchor(frame)
	if BFL:IsSecret(frame) or not frame or frame == UIParent then return false end
	return Call(BFL:GetModule("SkinEngine"), "CanSkinOwnedFrame", frame) == true
end

function MSUFSkin:GetMenuSurfaceMixin(base)
	if BFL:IsSecret(base) or type(base) ~= "table" or not self:CanSkinMenuDescriptions()
		or not self.capabilities.menuSurface then return end
	self.menuSurfaceMixins = self.menuSurfaceMixins or setmetatable({}, { __mode = "k" })
	local mixins = self.menuSurfaceMixins
	if mixins[base] then return mixins[base] end
	local mixin = Call(self.scope, "CreateMenuMixin", base)
	if BFL:IsSecret(mixin) or type(mixin) ~= "table" then return end
	mixins[base], mixins[mixin] = mixin, mixin
	return mixin
end

function MSUFSkin:RefreshMenuDropdown(dropdown, state)
	if not self:IsOwnedMenuAnchor(dropdown) then return end
	if dropdown.menuMixin ~= state.applied then
		state.original = dropdown.menuMixin
	end
	local base = state.original or (MenuVariants and MenuVariants.GetDefaultMenuMixin and MenuVariants.GetDefaultMenuMixin())
	local mixin = self:GetMenuSurfaceMixin(base)
	local desired = mixin or state.original
	state.applied = desired
	if dropdown.menuMixin ~= desired then
		dropdown.menuMixin = desired
		return true
	end
end

function MSUFSkin:PrepareMenuDropdown(dropdown)
	if not self:IsOwnedMenuAnchor(dropdown) or type(dropdown.GenerateMenu) ~= "function" then return end
	self.menuDropdowns = self.menuDropdowns or setmetatable({}, { __mode = "k" })
	local state = self.menuDropdowns[dropdown]
	if not state then
		state = { original = dropdown.menuMixin }
		self.menuDropdowns[dropdown] = state
	end
	if InCombatLockdown and InCombatLockdown() then
		self.menuSurfacePending = true
		return
	end
	self:RefreshMenuDropdown(dropdown, state)
end

function MSUFSkin:RefreshMenuDropdowns()
	if not self.menuDropdowns or (InCombatLockdown and InCombatLockdown()) then return end
	self.menuSurfacePending = nil
	for dropdown, state in pairs(self.menuDropdowns) do
		if self:RefreshMenuDropdown(dropdown, state) and Call(dropdown, "IsShown") then
			Call(dropdown, "GenerateMenu")
		end
	end
end

function MSUFSkin:GetCaptionButtonSize()
	if self.capabilities and self.capabilities.captionActions then return CAPTION_SIZE end
end

function MSUFSkin:SkinControl(control, kind, active, direction)
	local style = CONTROL_STYLES[kind]
	local scope = self.scope
	if not self:IsAvailable() or not style or type(scope[style.method]) ~= "function" then return false end
	if style.capability and not self.capabilities[style.capability] then return false end
	local current = self.controls and self.controls[control]
	if InCombatLockdown and InCombatLockdown() then
		if not current or current.kind ~= kind or current.active ~= active or current.direction ~= direction then
			self.pendingControls = self.pendingControls or setmetatable({}, { __mode = "k" })
			self.pendingControls[control] = { kind = kind, active = active, direction = direction }
		elseif self.pendingControls then
			self.pendingControls[control] = nil
		end
		-- Keep native widgets intact until the combat retry can adopt them.
		return current ~= nil or WIDGET_RETRIES[kind] ~= nil
	end
	if self.pendingControls then self.pendingControls[control] = nil end
	if current then
		if current.kind == kind and current.direction == direction then
			if active ~= nil and current.active ~= active then
				local ok, result = Call(scope, "SetActive", control, active)
				if ok and result == "applied" then current.active = active end
			end
			return true
		end
		if not (current.direction and direction) then
			if not self:ReleaseControl(control) then return true end
		end
	end

	local options = { role = style.role, activeRole = style.activeRole, active = active, listItem = style.listItem }
	local ok, result
	if style.action then
		options.direction = direction
		if kind == "close" and self.capabilities.captionActions then options.appearance = "caption" end
		ok, result = Call(scope, style.method, control, style.action, options)
	else
		if kind == "dropdown" then
			options.trigger = control.Button or control.MenuArrowButton or control.ArrowButton
			options.arrow = control.BFL_MSUFDropdownArrow
		end
		ok, result = Call(scope, style.method, control, options)
	end
	if ok and type(scope.GetTargetStatus) == "function" then
		result = Call(scope, "GetTargetStatus", control) or result
	end
	if not ok or (result ~= "applied" and not (style.action and result == "native")) then
		-- Cancel accepted work that MapkoSkin queued without painting it.
		if self:OwnsControl(control) then
			if not self:ReleaseControl(control) then return true end
		elseif ok then
			Call(scope, "Release", control)
		end
		return false
	end
	-- MapkoSkin 2.3 treats an explicit false in SkinTab's options as unset.
	-- Set the inactive state through the API that preserves the boolean.
	if kind == "tab" and active == false and (self.api.minor or 0) < 4 then
		ok, result = Call(scope, "SetActive", control, false)
		if not ok or result ~= "applied" then
			Call(scope, "Release", control)
			return false
		end
	end
	self.controls = self.controls or setmetatable({}, { __mode = "k" })
	self.controls[control] = { kind = kind, active = active, direction = direction }
	return true
end

-- MapkoSkin anchors its 22-unit caption controls to the supplied Close button.
local CAPTION_GAP = 1

local function PlaceCaptionClose(engine, frame, ratio)
	local close = frame.CloseButton
	local size = CAPTION_SIZE * ratio
	engine:SetFrameSize(close, size, size)
	engine:SetFramePoints(close, { { "TOPRIGHT", frame, "TOPRIGHT", -4 * ratio, -3 * ratio } })
end

function MSUFSkin:LayoutSettingsCaption(frame)
	self.settingsCaptionPending = nil
	local close = frame and frame.CloseButton
	local engine = BFL:GetModule("SkinEngine")
	if not (self:GetCaptionButtonSize() and engine and engine:IsMSUFControl(close, "close")
		and engine:CanSkinOwnedFrame(close)) then return end
	if InCombatLockdown and InCombatLockdown() then
		self.settingsCaptionPending = true
		return
	end

	-- Settings can have its own effective scale after docking or fitting a small screen.
	local mainClose = BFL.MainFrame and BFL.MainFrame.CloseButton
	local scale = close:GetEffectiveScale()
	local mainScale = mainClose and mainClose:GetEffectiveScale() or scale
	if BFL:IsSecret(scale) or BFL:IsSecret(mainScale) or scale <= 0 or mainScale <= 0 then return end
	PlaceCaptionClose(engine, frame, math.min(1, mainScale / scale))
end

local function LayoutMainWindowCaption(frame, actionCount)
	local engine = BFL:GetModule("SkinEngine")
	local close, lock = frame.CloseButton, frame.WindowLockButton
	if not (engine and close and lock) then return end
	if actionCount then PlaceCaptionClose(engine, frame, 1) end
	local reservedWidth = (actionCount or 0) * (CAPTION_SIZE + CAPTION_GAP)
	engine:SetFramePoints(lock, { { "RIGHT", close, "LEFT", -3 - reservedWidth, 0 } })
end

function MSUFSkin:RefreshMainWindow(frame)
	local scope = self.scope
	if not self:IsAvailable() or type(scope.RegisterWindow) ~= "function" then return end
	if InCombatLockdown and InCombatLockdown() then
		self.mainWindowPending = true
		return
	end
	self.mainWindowPending = nil
	local friendsUI = BFL:GetModule("FriendsUI")
	local db = BFL:GetModule("DB")
	local modern = friendsUI and friendsUI:IsModernActive()
	local windowGeometry = self.capabilities.windowGeometry == true
		and type(scope.GetWindowState) == "function" and type(scope.RestoreWindowGeometry) == "function"
	local actionCount = windowGeometry and 2 or 1
	if not (frame.CloseButton and modern and db and not db:Get("useUIPanelSystem")) then
		if self.mainWindow then
			local ok, status = Call(scope, "Release", self.mainWindow)
			if not ok or status ~= "released" then return end
			self.mainWindow = nil
			self.mainWindowTabSide = nil
		end
		LayoutMainWindowCaption(frame, modern and 0 or nil)
		return
	end
	local fitInset = windowGeometry and self.capabilities.windowFitBounds
		and friendsUI.GetSideTabFitInset and friendsUI:GetSideTabFitInset()
	local fitSide = fitInset and friendsUI:GetSideTabPosition() or nil
	if self.mainWindow == frame then
		local status = Call(scope, "GetTargetStatus", frame)
		if status == "failed" or status == "released" or status == "unknown-target" then
			self.mainWindow = nil
		elseif fitSide == self.mainWindowTabSide then
			LayoutMainWindowCaption(frame, status == "suspended" and 0 or actionCount)
			return
		elseif not self:RestoreMainWindowGeometry(frame) then
			self.mainWindowPending = true
			return
		end
	end
	local options = {
		closeButton = frame.CloseButton, minimize = true, title = ADDON_NAME,
		maximize = windowGeometry,
	}
	if windowGeometry then options.showOnRelease = false end
	if fitSide then options.fitInsets = { [fitSide] = fitInset } end
	local ok, status = Call(scope, "RegisterWindow", frame, options)
	if ok then
		self.mainWindow = frame
		self.mainWindowTabSide = fitSide
	end
	LayoutMainWindowCaption(frame, ok and status ~= "suspended" and actionCount or 0)
end

function MSUFSkin:IsMainWindowFitted(frame)
	if not frame or self.mainWindow ~= frame then return false end
	local state = Call(self.scope, "GetWindowState", frame)
	return type(state) == "table" and state.fitted == true
end

function MSUFSkin:RestoreMainWindowGeometry(frame)
	if not self:IsMainWindowFitted(frame) then return true end
	return Call(self.scope, "RestoreWindowGeometry", frame) == true
end

function MSUFSkin:Release()
	if (self.surfaces or self.controls or self.mainWindow or self.hasMenuDescriptions or self.menuSurfaceMixins)
		and Call(self.scope, "ReleaseAll") then
		self.surfaces = nil
		self.controls = nil
		self.mainWindow = nil
		self.mainWindowTabSide = nil
		self.menuSurfaceMixins = nil
		self.hasMenuDescriptions = nil
	end
	self.mainWindowPending = nil
	self.settingsCaptionPending = nil
	self.pendingControls = nil
	self.palette = nil
end
