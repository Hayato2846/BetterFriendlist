-- Use window surfaces and artwork from the installed atrocityEssentials skin toolkit.
local ADDON_NAME, BFL = ...
local AtrocitySkin = BFL:RegisterModule("AtrocitySkin", {})

local CLOSE_ICON = "Interface\\AddOns\\atrocityEssentials\\Media\\GUITextures\\aesClose.png"
local STYLE_CHANGES = { colors = true, font = true, accent = true }

local function GetAddon()
	local addon = _G.atrocityEssentials
	if type(addon) == "table" then return addon end
end

local function ReadColor(color)
	if type(color) ~= "table" then return end
	local r, g, b = color.r or color[1], color.g or color[2], color.b or color[3]
	if type(r) == "number" and type(g) == "number" and type(b) == "number" then
		return r, g, b, color.a or color[4] or 1
	end
end

function AtrocitySkin:ClaimPublicAPI()
	if not BFL.IsMainline or self.claimAttempted then return end
	local addon = GetAddon()
	local api = addon and addon.SkinAPI
	if type(api) ~= "table" or type(api.version) ~= "number" or api.version < 1
		or type(api.Claim) ~= "function" or type(api.GetStyle) ~= "function"
		or type(api.Backdrop) ~= "function" or type(api.RegisterCallback) ~= "function" then
		return
	end
	self.claimAttempted = true
	local ok, claimed = pcall(api.Claim, ADDON_NAME)
	if ok and claimed ~= false then
		self.publicAPI = api
		self.hasNativeSkin = false
	end
end

function AtrocitySkin:ReadPublicStyle(style)
	local palette = type(style.palette) == "table" and style.palette or style
	self.publicStyle = {
		palette = {
			window = style.background or palette.window,
			border = style.border or palette.border,
			brand = style.accent or palette.brand,
			panel = palette.panel,
			control = palette.control,
			hover = palette.hover,
			selectedA = palette.selectedA,
			brandRestA = palette.brandRestA,
		},
		font = style.font,
		closeIcon = style.closeIcon,
		arrowIcon = style.arrowIcon,
	}
	return self.publicStyle
end

function AtrocitySkin:GetPublicStyle()
	if self.publicStyle then return self.publicStyle end
	local ok, style = pcall(self.publicAPI.GetStyle)
	if ok and type(style) == "table" then return self:ReadPublicStyle(style) end
end

function AtrocitySkin:Initialize()
	self:ClaimPublicAPI()
	if not self.publicAPI or self.callbackRegistered then return end
	local ok, registered = pcall(self.publicAPI.RegisterCallback, "BFL", function(what, style)
		if not STYLE_CHANGES[what] then return end
		self.publicStyle = nil
		if type(style) == "table" then self:ReadPublicStyle(style) end
		if self.updateTimer then return end
		self.updateTimer = C_Timer.NewTimer(0, function()
			self.updateTimer = nil
			if BFL:GetEffectiveTheme() == "atrocity" then
				local manager = BFL:GetModule("ThemeManager")
				manager:ApplyCurrentTheme("atrocity-appearance")
			end
		end)
	end)
	self.callbackRegistered = ok and registered ~= false
end

-- OptionalDeps loads AES first. Claim before its BFL ADDON_LOADED skin dispatch.
AtrocitySkin:ClaimPublicAPI()

function AtrocitySkin:GetAPI()
	if not BFL.IsMainline then
		return nil
	end
	if self.publicAPI then return self.publicAPI end
	if not self.api then
		local addon = GetAddon()
		local namespace = addon and addon.NS
		local skins = type(namespace) == "table" and namespace.Skins
		local settings = type(namespace) == "table" and namespace.db
		local profile = settings and settings.profile
		local skinSettings = profile and profile.BlizzardSkinning
		if type(skins) ~= "table" or type(skins.Backdrop) ~= "function" or type(skins.IsActive) ~= "function"
			or type(skins.palette) ~= "table" or type(skinSettings) ~= "table" then
			return nil
		end

		local ok, active = pcall(skins.IsActive, skins)
		if not ok then
			return nil
		end
		-- AES dispatches its own skin once per load and installs persistent hooks.
		-- Treat its ownership as fixed until reload, like AES's Addon Skins switches.
		local addonSkins = skinSettings.Frames and skinSettings.Frames.Skins
		self.hasNativeSkin = active == true and (not addonSkins or addonSkins.BetterFriendlist ~= false)
		self.api = skins
	end
	if not self.hasNativeSkin then
		return self.api
	end
end

function AtrocitySkin:IsNativeSkinEnabled()
	self:GetAPI()
	return self.hasNativeSkin == true
end

function AtrocitySkin:GetThemeNoticeKey(theme)
	if self:IsNativeSkinEnabled() then return "SETTINGS_THEME_ATROCITY_CONFLICT" end
	if theme == "atrocity" and self.api and not self.publicAPI then
		return "SETTINGS_THEME_ATROCITY_LEGACY"
	end
end

function AtrocitySkin:GetPalette()
	if self.publicAPI then
		local style = self:GetPublicStyle()
		if style then return style.palette end
		return
	end
	local api = self:GetAPI()
	if not api then
		return nil
	end
	local settings = _G.atrocityEssentials.NS.db.profile.BlizzardSkinning
	return api.palette, settings
end

function AtrocitySkin:GetFont()
	local style = self.publicAPI and self:GetPublicStyle()
	local font = style and style.font
	if type(font) == "table" then font = font.path end
	if type(font) == "string" and font ~= "" then return font end
end

function AtrocitySkin:GetCloseButtonStyle()
	local palette = self:GetPalette()
	if not palette then return end

	local r, g, b = ReadColor(palette.hover)
	local hr, hg, hb = ReadColor(palette.brand)
	if not r or not hr then return end
	local hoverColor = { hr, hg, hb }
	local style = self.publicStyle
	local icon = style and style.closeIcon
	return type(icon) == "string" and icon ~= "" and icon or CLOSE_ICON, {
		color = { r, g, b },
		hoverColor = hoverColor,
		downColor = hoverColor,
		size = 13,
		stripRegions = true,
		additiveHover = false,
	}
end

function AtrocitySkin:ShowDropdown(dropdown)
	local api = self:GetAPI()
	if not api or type(api.DropDown) ~= "function" or type(api.GetBackdrop) ~= "function"
		or (InCombatLockdown and InCombatLockdown()) then
		return
	end

	local layer = dropdown.BFL_AtrocityDropdown
	if not layer then
		-- AES owns this artwork. Its texture resets and hooks must stay off the live dropdown.
		layer = CreateFrame("Frame", nil, dropdown)
		layer:Hide()
		layer:EnableMouse(false)
		layer:SetAllPoints(dropdown)
		layer.BFL_DarkManagedSubtree = true
		dropdown.BFL_AtrocityDropdown = layer
	end
	local backdrop = layer.BFL_AtrocityDropdownBackdrop
	if not backdrop then
		local ok, result = pcall(function()
			api.DropDown(layer)
			return api.GetBackdrop(layer)
		end)
		if not ok or not result then return end
		backdrop = result
		layer.BFL_AtrocityDropdownBackdrop = backdrop
	end
	local style = self.publicAPI and self:GetPublicStyle()
	if style and layer.BFL_AtrocityStyle ~= style then
		local r, g, b, a = ReadColor(style.palette.control)
		if r and type(api.SetFill) == "function" then api.SetFill(backdrop, r, g, b, a) end
		r, g, b, a = ReadColor(style.palette.border)
		if r and backdrop.SetBackdropBorderColor then backdrop:SetBackdropBorderColor(r, g, b, a) end
		layer.BFL_AtrocityStyle = style
	end
	local level = dropdown:GetFrameLevel()
	layer:SetFrameLevel(level)
	backdrop:SetFrameLevel(math.max(level - 1, 0))
	layer:Show()
	return layer
end

local function ApplyArrowTexture(api, arrow, direction, style)
	api.ArrowTexture(arrow, direction, 15)
	local icon = style and style.arrowIcon
	if type(icon) == "string" and icon ~= "" then arrow:SetTexture(icon) end
end

function AtrocitySkin:CreateScrollbarArtwork(widget, direction)
	local api = self:GetAPI()
	local palette = self:GetPalette()
	if not api or type(api.ArrowTexture) ~= "function" or type(api.SetFill) ~= "function"
		or not palette or not ReadColor(palette.brand) then return end

	local layer = CreateFrame("Frame", nil, widget)
	layer:EnableMouse(false)
	layer:Hide()
	layer:SetAllPoints(widget)
	layer:SetFrameLevel(widget:GetFrameLevel())
	if direction then
		local arrow = layer:CreateTexture(nil, "OVERLAY")
		local style = self.publicStyle
		if pcall(ApplyArrowTexture, api, arrow, direction, style) then
			return { layer = layer, arrow = arrow, direction = direction, style = style, rest = { arrow:GetVertexColor() } }
		end
	else
		local bd = self:CreateBackdrop(layer)
		if bd then
			bd:SetFrameLevel(widget:GetFrameLevel())
			return { layer = layer, thumb = bd }
		end
	end
end

function AtrocitySkin:PaintScrollbarArtwork(art, enabled, hot)
	local api = self:GetAPI()
	local palette = self:GetPalette()
	if not api or not palette then return end
	local r, g, b = ReadColor(palette.brand)
	if not r then return end
	if art.arrow then
		local style = self.publicStyle
		if style and style ~= art.style and pcall(ApplyArrowTexture, api, art.arrow, art.direction, style) then
			art.style = style
			art.rest = { art.arrow:GetVertexColor() }
		end
		if not (hot and enabled) then r, g, b = unpack(art.rest) end
		art.arrow:SetVertexColor(r, g, b, 1)
	else
		api.SetFill(art.thumb, r, g, b, hot and 0.75 or (palette.brandRestA or 0.35))
	end
	art.layer:SetAlpha(enabled and 1 or 0.35)
	art.layer:Show()
end

function AtrocitySkin:CreateBackdrop(frame)
	local api = self:GetAPI()
	if api and not (InCombatLockdown and InCombatLockdown()) then
		local ok, backdrop = pcall(api.Backdrop, frame)
		if ok then
			return backdrop
		end
	end
end
