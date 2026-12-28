local ADDON_NAME, BFL = ...

local FriendsUI = BFL:RegisterModule("FriendsUI", {})
BFL.FriendsUI = FriendsUI

local STYLE_MODERN = "modern"
local STYLE_TABLE = "table"
local function IsModernStyle(style) return style == STYLE_MODERN or style == STYLE_TABLE end
local STYLE_LEGACY = "legacy"
local MODERN_LAYOUT_KEY = "RetailModern"
local LEGACY_LAYOUT_KEY = "Default"
-- Keep one consistent Modern list gutter: content ends 18 px before the shared
-- right edge and the MinimalScrollBar begins 7 px after the content viewport.
-- Moving the gap itself shifts the visible scrollbar without changing row width.
local MODERN_SCROLL_BOX_RIGHT_INSET = 18
local MODERN_SCROLL_BAR_GAP = 7
local MODERN_MSUF_SCROLL_BAR_GAP = 6
local MODERN_DIRECTORY_HEADER_HEIGHT = 28
local MODERN_THEMED_SIDE_TAB_WIDTH = 38
local MODERN_THEMED_SIDE_TAB_OFFSET_X = -3
local MODERN_PORTRAIT_SIZE = 60
local MODERN_THEMED_PORTRAIT_SIZE = 42
local MODERN_THEMED_PORTRAIT_OFFSET_X = 8
local MODERN_THEMED_PORTRAIT_OFFSET_Y = -6
-- The custom TGAs already carry a gold palette with an average G/R ratio of
-- roughly 0.845. Preserve that luminance and calibrate only the color channels:
-- 0.845 * 0.9704 ~= Blizzard's 0.82 gold ratio. Inactive scales both channels
-- equally, so its hue remains identical without the brown cast from desaturation.
local CUSTOM_TAB_ICON_ACTIVE_COLOR = { 1, 0.9704, 0 }
local CUSTOM_TAB_ICON_INACTIVE_COLOR = { 0.68, 0.659872, 0 }
local LEGACY_HEADER_DROPDOWN_FIELDS = { "QuickFilterDropdown", "PrimarySortDropdown", "SecondarySortDropdown" }
local POPULATED_ONLY_SECTIONS = {
	quick_join = true,
	friend_requests = true,
}

FriendsUI.STYLE_MODERN = STYLE_MODERN
FriendsUI.STYLE_TABLE = STYLE_TABLE
FriendsUI.STYLE_LEGACY = STYLE_LEGACY
FriendsUI.MODERN_LAYOUT_KEY = MODERN_LAYOUT_KEY
FriendsUI.LEGACY_LAYOUT_KEY = LEGACY_LAYOUT_KEY

local SECTION_DEFINITIONS = {
	{
		id = "friends",
		labelKey = "FRIENDS_UI_SECTION_FRIENDS",
		activeAtlas = "friends-icon-tab-friends",
		inactiveAtlas = "friends-icon-tab-friends-inactive",
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\users.blp",
		bottomTab = 1,
		topTab = 1,
	},
	{
		id = "recent_allies",
		contentFrame = "RecentAlliesFrame",
		labelKey = "FRIENDS_UI_SECTION_RECENT_ALLIES",
		activeAtlas = "friends-icon-tab-recentallies",
		inactiveAtlas = "friends-icon-tab-recentallies-inactive",
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\clock.blp",
		bottomTab = 1,
		topTab = 2,
	},
	{
		id = "quick_join",
		contentFrame = "QuickJoinFrame",
		labelKey = "FRIENDS_UI_SECTION_QUICK_JOIN",
		activeAtlas = "friends-icon-tab-quickjoin",
		inactiveAtlas = "friends-icon-tab-quickjoin-inactive",
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\user-plus.blp",
		bottomTab = 4,
	},
	{
		id = "friend_requests",
		labelKey = "FRIENDS_UI_SECTION_REQUESTS",
		activeAtlas = "friends-icon-tab-friendRequest",
		inactiveAtlas = "friends-icon-tab-friendRequest-inactive",
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\git-pull-request.blp",
	},
	{
		id = "recruit_a_friend",
		contentFrame = "RecruitAFriendFrame",
		labelKey = "FRIENDS_UI_SECTION_RECRUIT_A_FRIEND",
		activeAtlas = "friends-icon-tab-recruitFriends",
		inactiveAtlas = "friends-icon-tab-recruitFriends-inactive",
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\user-check.blp",
		bottomTab = 1,
		topTab = 3,
	},
	{
		id = "raid",
		contentFrame = "RaidFrame",
		labelKey = "FRIENDS_UI_SECTION_RAID",
		activeAtlas = "friends-icon-tab-raid",
		inactiveAtlas = "friends-icon-tab-raid-inactive",
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\users.blp",
		bottomTab = 3,
	},
	{
		id = "guild",
		contentFrame = "GuildFrame",
		labelKey = "FRIENDS_UI_SECTION_GUILD",
		activeAtlas = "friends-icon-tab-guild",
		inactiveAtlas = "friends-icon-tab-guild-inactive",
		customTexture = "Interface\\AddOns\\BetterFriendlist\\Icons\\friends-icon-tab-guild.tga",
		iconOffsetX = -4,
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\guild.blp",
		bottomTab = 1,
		topTab = 4,
	},
	{
		id = "who",
		contentFrame = "WhoFrame",
		labelKey = "FRIENDS_UI_SECTION_WHO",
		activeAtlas = "friends-icon-tab-who",
		inactiveAtlas = "friends-icon-tab-who-inactive",
		customTexture = "Interface\\AddOns\\BetterFriendlist\\Icons\\friends-icon-tab-who.tga",
		iconOffsetX = -4,
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\user.blp",
		bottomTab = 2,
	},
}

local SECTION_BY_ID = {}
local DEFAULT_SECTION_ORDER = {}
for _, definition in ipairs(SECTION_DEFINITIONS) do
	SECTION_BY_ID[definition.id] = definition
	DEFAULT_SECTION_ORDER[#DEFAULT_SECTION_ORDER + 1] = definition.id
end

local CONTACT_CHROME = {
	friends = { filterBar = true, friendsFilter = true, sort = true, action = "add_friend" },
	recent_allies = { filterBar = true, recentFilter = true, action = "add_friend" },
	recruit_a_friend = { filterBar = true, searchOnly = true },
	friend_requests = { action = "add_friend" },
	quick_join = { action = "quick_join" },
	guild = { filterBar = true, action = "guild_actions" },
	who = { filterBar = true, action = "who_actions" },
}

local FRIENDS_RESTRICTED_SECTIONS = {
	friends = true,
	recent_allies = true,
	quick_join = true,
	friend_requests = true,
	recruit_a_friend = true,
}

local function GetL()
	return BFL.L or _G.BFL_L or {}
end

local function GetDB()
	local DB = BFL:GetModule("DB")
	return DB and DB:Get() or BetterFriendlistDB
end

local function SetDBValue(key, value)
	local DB = BFL:GetModule("DB")
	if DB and DB.Set then
		DB:Set(key, value)
	elseif BetterFriendlistDB then
		BetterFriendlistDB[key] = value
		if BFL.SettingsVersion then
			BFL.SettingsVersion = BFL.SettingsVersion + 1
		end
	end
end

local function CopyMap(source)
	local copy = {}
	for key, value in pairs(type(source) == "table" and source or {}) do
		copy[key] = value
	end
	return copy
end

local function IsFrame(frame)
	return frame and frame.GetObjectType ~= nil
end

local function IsLayoutFrame(frame)
	return IsFrame(frame)
		and frame.GetNumPoints ~= nil
		and frame.GetPoint ~= nil
		and frame.GetParent ~= nil
		and frame.SetParent ~= nil
		and frame.GetFrameLevel ~= nil
		and frame.SetFrameLevel ~= nil
end

local function SafeShow(frame, shown)
	if not IsFrame(frame) then
		return
	end
	if shown then
		frame:Show()
	else
		frame:Hide()
	end
end

-- Runtime Modern buttons keep the visual/lifecycle handlers supplied by their
-- concrete template. Text actions use SharedButtonTemplate, while compact
-- icon-only actions can opt into SquareIconButtonTemplate. Only forward BFL's
-- application click handler; hover and mouse-state behavior must stay with the
-- template that owns the button.

local function ApplyAtlasTexture(texture, atlas, fallback)
	if not texture then
		return
	end
	if BFL.SetTextureOrAtlas then
		BFL.SetTextureOrAtlas(texture, atlas, fallback, true)
	elseif fallback then
		texture:SetTexture(fallback)
	end
end

local MODERN_BLIZZARD_THEME_COLORS = {
	background = { 0.04, 0.04, 0.04, 1 },
	surface = { 0.12, 0.09, 0.07, 0.34 },
	inset = { 0, 0, 0, 0 },
	control = { 1, 1, 1, 1 },
	border = { 1, 1, 1, 1 },
	accent = { 1, 0.82, 0, 1 },
	text = { 1, 1, 1, 1 },
	disabledText = { 0.5, 0.5, 0.5, 1 },
	hover = { 1, 1, 1, 1 },
	selected = { 1, 1, 1, 1 },
	scrollThumb = { 1, 1, 1, 1 },
	icon = { 1, 0.82, 0, 1 },
}

local MODERN_ELVUI_THEME_COLORS = {
	background = { 0.055, 0.055, 0.055, 0.96 },
	surface = { 0.055, 0.055, 0.055, 0.42 },
	inset = { 0, 0, 0, 0 },
	control = { 1, 1, 1, 1 },
	border = { 1, 1, 1, 1 },
	accent = { 1, 0.82, 0, 1 },
	text = { 1, 1, 1, 1 },
	disabledText = { 0.5, 0.5, 0.5, 1 },
	hover = { 1, 1, 1, 1 },
	selected = { 1, 1, 1, 1 },
	scrollThumb = { 1, 1, 1, 1 },
	icon = { 1, 0.82, 0, 1 },
}

local MODERN_WHITE = { 1, 1, 1, 1 }
local REAL_ID_WARNING_BLIZZARD_BACKGROUND = { 0, 0, 0, 0.85 }
local ATLAS_TINT_CACHE = setmetatable({}, { __mode = "k" })
local OPAQUE_THEME_COLOR_CACHE = setmetatable({}, { __mode = "k" })
local REAL_ID_WARNING_COLOR_CACHE = setmetatable({}, { __mode = "k" })

local function CopyThemeColor(color, fallback)
	color = type(color) == "table" and color or fallback
	fallback = fallback or { 1, 1, 1, 1 }
	return {
		color and (color[1] or color.r) or fallback[1],
		color and (color[2] or color.g) or fallback[2],
		color and (color[3] or color.b) or fallback[3],
		color and (color[4] ~= nil and color[4] or color.a) or fallback[4],
	}
end

local function OpaqueThemeColor(color)
	color = color or MODERN_BLIZZARD_THEME_COLORS.accent
	local r, g, b = color[1] or color.r or 1, color[2] or color.g or 1, color[3] or color.b or 1
	local cached = OPAQUE_THEME_COLOR_CACHE[color]
	if cached and cached[1] == r and cached[2] == g and cached[3] == b then
		return cached
	end
	cached = { r, g, b, 1 }
	OPAQUE_THEME_COLOR_CACHE[color] = cached
	return cached
end

local function ApplyTextureColor(texture, color)
	if texture and texture.SetVertexColor and color then
		texture:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
	end
end

local function ApplySolidTextureColor(texture, color)
	if texture and texture.SetColorTexture and color then
		texture:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
	end
end

local function ResolveRealIDWarningBackground(palette, theme)
	if theme == "blizzard" or type(palette) ~= "table" then
		return REAL_ID_WARNING_BLIZZARD_BACKGROUND
	end

	-- Theme content backgrounds are intentionally translucent so the main
	-- window shell can remain visible. The Real ID notice is a modal privacy
	-- warning and needs an independently opaque surface, matching Blizzard's
	-- DIALOG overlay rather than the normal content wash.
	local source = palette.panel or palette.background or REAL_ID_WARNING_BLIZZARD_BACKGROUND
	local r = source[1] or source.r or 0
	local g = source[2] or source.g or 0
	local b = source[3] or source.b or 0
	local a = math.max(source[4] ~= nil and source[4] or source.a or 1, 0.94)
	local cached = REAL_ID_WARNING_COLOR_CACHE[source]
	if cached and cached[1] == r and cached[2] == g and cached[3] == b and cached[4] == a then
		return cached
	end
	cached = { r, g, b, a }
	REAL_ID_WARNING_COLOR_CACHE[source] = cached
	return cached
end

local function ApplyModernOwnedSurface(frame, color, shown)
	if not (frame and frame.CreateTexture) then
		return
	end
	local surface = frame.BFL_ModernThemeSurface
	if not surface then
		surface = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
		surface:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
		surface:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
		frame.BFL_ModernThemeSurface = surface
	end
	ApplySolidTextureColor(surface, color)
	surface:SetShown(shown == true)
end

local function ApplyThemedFontColor(owner, fontString, color, themed)
	if not (themed and owner and fontString and color) then
		return
	end
	local SkinEngine = BFL:GetModule("SkinEngine")
	if SkinEngine and SkinEngine.SetFontColor then
		SkinEngine:SetFontColor(owner, fontString, color[1], color[2], color[3], color[4] or 1)
	elseif fontString.SetTextColor then
		fontString:SetTextColor(color[1], color[2], color[3], color[4] or 1)
	end
end

local function GetAtlasTint(color)
	color = color or MODERN_BLIZZARD_THEME_COLORS.surface
	local cached = ATLAS_TINT_CACHE[color]
	if
		cached
		and cached._sourceR == color[1]
		and cached._sourceG == color[2]
		and cached._sourceB == color[3]
	then
		return cached
	end
	-- Blizzard atlases already contain light and shadow information. Mixing the
	-- requested surface toward white preserves that relief while BFL's owned
	-- flat-color layers carry the actual theme color.
	local tint = {
		0.52 + (color[1] or 0) * 0.48,
		0.52 + (color[2] or 0) * 0.48,
		0.52 + (color[3] or 0) * 0.48,
		1,
	}
	tint._sourceR, tint._sourceG, tint._sourceB = color[1], color[2], color[3]
	ATLAS_TINT_CACHE[color] = tint
	return tint
end

local function SetTextureDesaturated(texture, desaturated)
	if texture and texture.SetDesaturated then
		texture:SetDesaturated(desaturated == true)
	end
end

local function ApplyModernAtlasColor(texture, color, themed)
	if not texture then
		return
	end
	SetTextureDesaturated(texture, themed)
	ApplyTextureColor(texture, themed and GetAtlasTint(color) or MODERN_BLIZZARD_THEME_COLORS.control)
end

local function GetControlFontString(control)
	if not control then
		return nil
	end
	return control.Text
		or control.TextRegion
		or control.SelectionText
		or (control.GetFontString and control:GetFontString())
end

local function ApplyModernControlTheme(control, palette, themed)
	if not control then
		return
	end
	if themed and not palette.externalControls then
		local SkinEngine = BFL:GetModule("SkinEngine")
		if SkinEngine and SkinEngine.IsMSUFControl and SkinEngine:IsMSUFControl(control) then
			if SkinEngine:IsMSUFControl(control, "dropdown") then return end
			local enabled = not control.IsEnabled or control:IsEnabled()
			ApplyThemedFontColor(control, GetControlFontString(control), enabled and palette.text or palette.disabledText, true)
			return
		end
		if SkinEngine and control.BFL_DarkButtonSkinned and SkinEngine:IsActive() then
			-- Stateful buttons own their backdrop and label colors, including when disabled.
			SkinEngine:RefreshButtonRenderer(control)
			return
		end
		if SkinEngine and SkinEngine.StyleBackdrop then
			SkinEngine:StyleBackdrop(control, palette.control, palette.border)
		end
	end
	ApplyThemedFontColor(control, GetControlFontString(control), palette.text, themed)
end

function FriendsUI:RefreshModernReadyCheckIconColor(button)
	button = button
		or (BetterFriendsFrame and BetterFriendsFrame.RaidFrame and BetterFriendsFrame.RaidFrame.ControlPanel
			and BetterFriendsFrame.RaidFrame.ControlPanel.ReadyCheckButton)
	if not (button and button.Icon and self:IsModernActive()) then
		return
	end

	local palette, themed = self:GetModernThemeColors()
	local enabled = true
	if button.IsEnabled then
		local enabledState = button:IsEnabled()
		enabled = enabledState ~= false and enabledState ~= nil and enabledState ~= 0
	end
	local color
	if enabled then
		color = themed and OpaqueThemeColor(palette.accent) or MODERN_BLIZZARD_THEME_COLORS.control
	else
		local disabledFont = button.GetDisabledFontObject and button:GetDisabledFontObject()
		if disabledFont and disabledFont.GetTextColor then
			local r, g, b, a = disabledFont:GetTextColor()
			color = { r, g, b, a or 1 }
		elseif GRAY_FONT_COLOR then
			local r, g, b, a = GRAY_FONT_COLOR:GetRGBA()
			color = { r, g, b, a or 1 }
		else
			color = palette.disabledText
		end
	end

	SetTextureDesaturated(button.Icon, themed or not enabled)
	ApplyTextureColor(button.Icon, color)
	button.Icon:SetAlpha(1)
end

local function SetModernSideTabGlowTheme(tab, palette, themed)
	if not tab then
		return
	end
	local nativeAnimation = tab.TabGlowAnimation
	local themeAnimation = tab.ThemeGlowAnimation
	local requested = tab.BFL_RequestGlowActive == true
	if themed then
		if nativeAnimation and nativeAnimation.IsPlaying and nativeAnimation:IsPlaying() then
			nativeAnimation:Stop()
		end
		if tab.ThemeGlow then
			ApplySolidTextureColor(tab.ThemeGlow, palette.accent)
			tab.ThemeGlow:SetShown(requested)
		end
		if requested and themeAnimation and themeAnimation.Play and (not themeAnimation.IsPlaying or not themeAnimation:IsPlaying()) then
			themeAnimation:Play()
		elseif not requested and themeAnimation and themeAnimation.Stop then
			themeAnimation:Stop()
		end
	else
		if themeAnimation and themeAnimation.Stop then
			themeAnimation:Stop()
		end
		if tab.ThemeGlow then
			tab.ThemeGlow:Hide()
		end
		if requested and nativeAnimation and nativeAnimation.Play and (not nativeAnimation.IsPlaying or not nativeAnimation:IsPlaying()) then
			nativeAnimation:Play()
		elseif not requested and nativeAnimation and nativeAnimation.Stop then
			nativeAnimation:Stop()
			if tab.TabGlow and tab.TabGlow.SetAlpha then
				tab.TabGlow:SetAlpha(0)
			end
		end
	end
end

local function GetSideTabIcon(tab)
	local layer = tab.BFL_ThemedIconLayer
	if layer and layer:IsShown() then return layer.Icon end
	return tab.Icon or tab.icon
end

local function SetSideTabIconLayer(tab, enabled)
	local nativeIcon = tab.Icon or tab.icon
	if not nativeIcon then return end
	local layer = tab.BFL_ThemedIconLayer
	if enabled then
		-- The flat shell does not use Blizzard's side-tab art or its Forever
		-- clipping mask. Keep the glyph above the reversible skin backdrop.
		if not layer then
			layer = CreateFrame("Frame", nil, tab)
			layer:EnableMouse(false)
			layer:SetAllPoints(tab)
			layer.BFL_DarkManagedSubtree = true
			layer.Icon = layer:CreateTexture(nil, "OVERLAY", nil, 4)
			tab.BFL_ThemedIconLayer = layer
		end
		layer:SetFrameLevel(tab:GetFrameLevel() + 2)
		nativeIcon:Hide()
		layer:Show()
	elseif layer and layer:IsShown() then
		layer:Hide()
		nativeIcon:Show()
	end
end

local function ApplyModernSideTabTheme(tab, palette, themed, selected)
	if not tab then
		return
	end
	local SkinEngine = BFL:GetModule("SkinEngine")
	local skinActive = themed and SkinEngine and SkinEngine.IsActive and SkinEngine:IsActive()
	local theme = FriendsUI.currentTheme
	SetSideTabIconLayer(tab, skinActive and (theme == "dark" or theme == "custom"))
	if themed and SkinEngine and SkinEngine.SkinMSUFControl and SkinEngine:SkinMSUFControl(tab, "tab", selected) then
		SkinEngine:SetFrameSize(tab, MODERN_THEMED_SIDE_TAB_WIDTH, tab:GetHeight())
		SetModernSideTabGlowTheme(tab, palette, true)
		return
	end
	if skinActive then
		tab.BFL_DarkManagedSelection = selected == true
		tab.BFL_DarkTabButton = true
		tab.BFL_DarkPreserveTabBackgroundOnPress = true
		tab.BFL_DarkPixelBorder = true
		SkinEngine:SetFrameSize(tab, MODERN_THEMED_SIDE_TAB_WIDTH, tab:GetHeight())
		local countShown = tab.Count and tab.Count.IsShown and tab.Count:IsShown()
		if tab.Icon then
			SkinEngine:SetRegionPoints(tab, tab.Icon, {
				{ "CENTER", tab, "CENTER", 0, countShown and 5 or 0 },
			})
		end
		if tab.Count then
			SkinEngine:SetRegionPoints(tab, tab.Count, {
				{ "BOTTOM", tab, "BOTTOM", 0, 6 },
			})
		end
		SkinEngine:SkinButton(tab, {
			variant = "tab",
			insets = { left = 0, right = 0, top = 0, bottom = 0 },
			textureAlpha = 0,
		})
		-- Keep the Retail icon and count, but replace the complete native
		-- common-sidetab shell with SkinEngine's flat, reversible backdrop.
		SkinEngine:ClearTextureObject(tab, tab.Background, 0)
		SkinEngine:ClearTextureObject(tab, tab.SelectedTexture, 0)
		SkinEngine:ClearTextureObject(tab, tab.HighlightTexture, 0)
		SkinEngine:ClearTextureObject(tab, tab.TabGlow, 0)
		tab.BFL_DarkButtonStateKey = nil
		SkinEngine:ApplyButtonState(tab)
	else
		tab.BFL_DarkManagedSelection = nil
		tab.BFL_DarkPreserveTabBackgroundOnPress = nil
		tab.BFL_DarkPixelBorder = nil
		if tab.SetChecked then
			tab:SetChecked(selected == true)
		elseif tab.SelectedTexture then
			tab.SelectedTexture:SetShown(selected == true)
		end
		if tab.HighlightTexture then
			tab.HighlightTexture:SetShown(tab:IsEnabled() and BFL:IsRegionMouseOver(tab))
		end
		ApplyModernAtlasColor(tab.Background, palette.control, false)
		ApplyModernAtlasColor(tab.SelectedTexture, palette.control, false)
		ApplyModernAtlasColor(tab.HighlightTexture, palette.accent, false)
		ApplyModernAtlasColor(tab.TabGlow, palette.accent, false)
	end
	SetModernSideTabGlowTheme(tab, palette, themed)
end

function FriendsUI:GetModernThemeColors(theme)
	theme = theme or self.currentTheme or (BFL.GetEffectiveTheme and BFL:GetEffectiveTheme()) or "blizzard"
	if theme == "elvui" then
		return MODERN_ELVUI_THEME_COLORS, false
	end
	if theme == "ellesmereui" then
		local EllesmereUISkin = BFL:GetModule("EllesmereUISkin")
		local colorVersion = EllesmereUISkin
			and EllesmereUISkin.GetPaletteVersion
			and EllesmereUISkin:GetPaletteVersion()
			or 0
		if
			self.modernThemeColors
			and self.modernThemeColorsTheme == theme
			and self.modernThemeColorsVersion == colorVersion
		then
			return self.modernThemeColors, true
		end
		local colors = EllesmereUISkin and EllesmereUISkin.GetPalette and EllesmereUISkin:GetPalette()
		if type(colors) ~= "table" then
			return MODERN_BLIZZARD_THEME_COLORS, false
		end
		self.modernThemeColors = colors
		self.modernThemeColorsTheme = theme
		self.modernThemeColorsVersion = colorVersion
		return colors, true
	end
	if theme ~= "dark" and theme ~= "custom" and theme ~= "atrocity" and theme ~= "msuf" then
		return MODERN_BLIZZARD_THEME_COLORS, false
	end

	local SkinEngine = BFL:GetModule("SkinEngine")
	if SkinEngine and SkinEngine.RefreshThemeColors and SkinEngine.activeTheme ~= theme then
		SkinEngine:RefreshThemeColors()
	end
	local colorVersion = SkinEngine and SkinEngine.themeColorVersion or 0
	if self.modernThemeColors and self.modernThemeColorsTheme == theme and self.modernThemeColorsVersion == colorVersion then
		return self.modernThemeColors, true
	end
	local colors = SkinEngine and SkinEngine.colors or {}
	local resolved = {
		background = CopyThemeColor(colors.panel, { 0, 0, 0, 0.68 }),
		surface = CopyThemeColor(colors.panelSoft, { 0.03, 0.03, 0.034, 0.42 }),
		inset = CopyThemeColor(colors.inset, { 0, 0, 0, 0.42 }),
		control = CopyThemeColor(colors.control, { 0.055, 0.055, 0.06, 0.42 }),
		border = CopyThemeColor(colors.borderSoft, { 0.22, 0.22, 0.24, 0.58 }),
		accent = CopyThemeColor(colors.accent, { 1, 0.82, 0, 0.62 }),
		text = CopyThemeColor(colors.text, { 0.92, 0.92, 0.92, 1 }),
		disabledText = CopyThemeColor(colors.disabledText, { 0.45, 0.45, 0.46, 0.85 }),
		hover = CopyThemeColor(colors.rowHover, { 1, 0.82, 0, 0.10 }),
		selected = CopyThemeColor(colors.rowDown, { 1, 0.82, 0, 0.14 }),
		scrollThumb = CopyThemeColor(colors.scrollThumb, { 0.42, 0.42, 0.44, 0.78 }),
		icon = CopyThemeColor(colors.icon, { 1, 0.82, 0, 0.90 }),
	}
	if theme == "msuf" then resolved.tabIcon = resolved.text end
	self.modernThemeColors = resolved
	self.modernThemeColorsTheme = theme
	self.modernThemeColorsVersion = colorVersion
	return resolved, true
end

function FriendsUI:GetModernHeaderControlOffsetY()
	local palette = self:GetModernThemeColors()
	return tonumber(palette and palette.headerControlOffsetY) or 4
end

local function ConstrainDropdownText(dropdown, leftInset, rightInset, fontReduction)
	local text = dropdown and (dropdown.Text or dropdown.TextRegion or dropdown.SelectionText)
	if not text then
		return
	end

	text:ClearAllPoints()
	text:SetPoint("LEFT", dropdown, "LEFT", leftInset or 5, 0)
	text:SetPoint("RIGHT", dropdown, "RIGHT", rightInset or -20, 0)
	text:SetJustifyH("CENTER")
	text:SetJustifyV("MIDDLE")
	if text.SetWordWrap then
		text:SetWordWrap(false)
	end
	if text.SetNonSpaceWrap then
		text:SetNonSpaceWrap(true)
	end
	if text.SetMaxLines then
		text:SetMaxLines(1)
	end
	if fontReduction and text.GetFont and text.SetFont then
		if not dropdown.BFLOriginalDropdownFont then
			dropdown.BFLOriginalDropdownFont = { text:GetFont() }
		end
		local fontPath, fontSize, fontFlags = unpack(dropdown.BFLOriginalDropdownFont)
		if fontPath and fontSize then
			text:SetFont(fontPath, math.max(10, fontSize - fontReduction), fontFlags)
		end
	end
end

function FriendsUI:ConstrainModernDropdownText(dropdown, fontReduction, defaultLeftInset)
	local _, themed = self:GetModernThemeColors()
	local leftInset = defaultLeftInset or 5
	ConstrainDropdownText(
		dropdown,
		themed and math.max(1, leftInset - 1) or leftInset,
		themed and -24 or -20,
		fontReduction
	)
end

local function ApplySectionIcon(texture, definition, selected)
	if not texture or not definition then
		return
	end
	local palette, themed = FriendsUI:GetModernThemeColors()
	local themedColor = palette.tabIcon or palette.accent
	local tabIcon = definition.tab and GetSideTabIcon(definition.tab) == texture
	local disabled = tabIcon and definition.tab.IsEnabled and not definition.tab:IsEnabled()
	if definition.customTexture then
		texture:SetTexture(definition.customTexture)
		texture:SetSize(32, 32)
		texture:SetTexCoord(0, 1, 0, 1)
		-- Custom tabs use one source texture for both states while Blizzard tabs
		-- have separate active/inactive atlases. Recreate that luminance step after
		-- desaturation so EUI's accent remains pure instead of mixing with the
		-- source artwork's baked gold.
		texture:SetDesaturated(themed or disabled)
		local color = themed and themedColor
			or (selected and CUSTOM_TAB_ICON_ACTIVE_COLOR or CUSTOM_TAB_ICON_INACTIVE_COLOR)
		local multiplier = themed and not selected and (tonumber(palette.customTabInactiveMultiplier) or 1) or 1
		texture:SetVertexColor(color[1] * multiplier, color[2] * multiplier, color[3] * multiplier, 1)
	else
		ApplyAtlasTexture(texture, selected and definition.activeAtlas or definition.inactiveAtlas, definition.fallback)
		texture:SetDesaturated(themed or disabled)
		local color = themed and themedColor or MODERN_BLIZZARD_THEME_COLORS.control
		texture:SetVertexColor(color[1], color[2], color[3], 1)
	end
	-- Keep content above mirrored tab artwork, including after a skin has
	-- hidden the same region as part of its native button chrome.
	texture:SetDrawLayer("OVERLAY", 4)
	texture:SetAlpha(disabled and 0.5 or 1)
	texture:Show()
end

function FriendsUI:ApplyFriendTabIcon(texture, sectionID, selected)
	local definition = SECTION_BY_ID[sectionID]
	if not definition then
		return false
	end
	ApplySectionIcon(texture, definition, selected == true)
	return true
end

function FriendsUI:HideModernLegacyHeaderDropdowns(header)
	if not header then
		return
	end

	for _, field in ipairs(LEGACY_HEADER_DROPDOWN_FIELDS) do
		local dropdown = header[field]
		if dropdown then
			if not dropdown._bflModernVisibilityGuardInstalled and dropdown.HookScript then
				dropdown._bflModernVisibilityGuardInstalled = true
				dropdown:HookScript("OnShow", function(control)
					local ui = BFL.FriendsUI or BFL:GetModule("FriendsUI")
					if ui and ui.IsModernActive and ui:IsModernActive() then
						control:Hide()
					end
				end)
			end
			SafeShow(dropdown, false)
		end
	end
end

local function AreFriendsDisabled()
	if not (C_SocialRestrictions and C_SocialRestrictions.IsFriendsDisabled) then
		return false
	end
	local ok, disabled = pcall(C_SocialRestrictions.IsFriendsDisabled)
	return ok and disabled == true
end

function FriendsUI:AreFriendsDisabled()
	return AreFriendsDisabled()
end

local function GetFriendInviteCount()
	if BFL.MockFriendInvites and BFL.MockFriendInvites.enabled then
		return #BFL.MockFriendInvites.invites
	end
	if BNGetNumFriendInvites then
		local ok, count = pcall(BNGetNumFriendInvites)
		if ok then
			return tonumber(count) or 0
		end
	end
	return 0
end

function FriendsUI:GetDefaultRequestedStyle(isRetail)
	if isRetail == nil then
		isRetail = BFL.IsRetail == true
	end
	return isRetail and STYLE_MODERN or STYLE_LEGACY
end

function FriendsUI:ResolveRequestedStyle(storedStyle, isRetail, onboardingVersion, requiredOnboardingVersion)
	if IsModernStyle(storedStyle) or storedStyle == STYLE_LEGACY then
		return storedStyle
	end
	if isRetail == true and (tonumber(onboardingVersion) or 0) < (tonumber(requiredOnboardingVersion) or 1) then
		return STYLE_LEGACY
	end
	return self:GetDefaultRequestedStyle(isRetail)
end

function FriendsUI:ComputeEffectiveStyle(requestedStyle, isRetail, socialUIAvailable, forceModern)
	if not IsModernStyle(requestedStyle) then
		return STYLE_LEGACY
	end
	if isRetail ~= true or (socialUIAvailable ~= true and forceModern ~= true) then
		return STYLE_LEGACY
	end
	if requestedStyle == STYLE_TABLE and not BFL.HasModernScrollBox then return STYLE_LEGACY end
	return requestedStyle
end

function FriendsUI:IsSocialUIAvailable()
	return BFL.IsMainline == true
		and C_SocialUI ~= nil
		and type(C_SocialUI.IsSystemEnabled) == "function"
end

function FriendsUI:IsSocialUIEnabled()
	if not self:IsSocialUIAvailable() then
		return false
	end
	local ok, enabled = pcall(C_SocialUI.IsSystemEnabled)
	return ok and not BFL:IsSecret(enabled) and enabled == true
end

function FriendsUI:IsModernForceEnabled()
	if not BFL.IsRetail then
		return false
	end
	local db = GetDB()
	return db and db.forceModernFriendsUI == true or false
end

-- Modern is BFL-owned. Blizzard may remotely disable its SocialUI frame while
-- leaving the 12.1 social backends enabled, so API presence is the capability
-- gate while IsSocialUIEnabled remains reserved for native-frame integration.
function FriendsUI:IsModernStyleSelectable()
	return self:IsSocialUIAvailable()
end

function FriendsUI:GetModernUnavailableReason()
	if self:IsModernStyleSelectable() then
		return nil
	end
	return BFL.L.SETTINGS_FRIENDS_UI_MODERN_UNAVAILABLE
		or "This client does not provide Blizzard's Social UI API. Modern is unavailable."
end

function FriendsUI:GetRequestedStyle()
	local db = GetDB()
	local style = db and db.friendsFrameStyle
	local onboardingVersion = db and db.appearanceOnboardingVersion or 0
	return self:ResolveRequestedStyle(
		style,
		BFL.IsRetail == true,
		onboardingVersion,
		BFL.APPEARANCE_ONBOARDING_VERSION or 1
	)
end

function FriendsUI:GetEffectiveStyle()
	return self:ComputeEffectiveStyle(
		self:GetRequestedStyle(),
		BFL.IsRetail == true,
		self:IsSocialUIAvailable(),
		self:IsModernForceEnabled()
	)
end

function FriendsUI:GetAppliedStyle()
	return self.appliedStyle or self:GetEffectiveStyle()
end

function FriendsUI:IsModernActive()
	return IsModernStyle(self:GetAppliedStyle())
end

function FriendsUI:IsTableActive()
	return self:GetAppliedStyle() == STYLE_TABLE
end

function FriendsUI:IsTableStyleSelectable()
	return self:IsModernStyleSelectable() and BFL.HasModernScrollBox == true
end

function FriendsUI:GetLayoutKeyForStyle(style)
	if style == STYLE_TABLE then return "RetailTable" end
	return style == STYLE_MODERN and MODERN_LAYOUT_KEY or LEGACY_LAYOUT_KEY
end

function FriendsUI:GetLayoutKey()
	return self:GetLayoutKeyForStyle(self:GetAppliedStyle())
end

function FriendsUI:ShouldShowInvitesInline(style)
	return not IsModernStyle(style or self:GetAppliedStyle())
end

function FriendsUI:GetSectionDefinitions()
	return SECTION_DEFINITIONS
end

function FriendsUI:NormalizeFriendTabOrder(order)
	local normalized = {}
	local seen = {}
	for _, sectionID in ipairs(type(order) == "table" and order or {}) do
		if SECTION_BY_ID[sectionID] and not seen[sectionID] then
			seen[sectionID] = true
			normalized[#normalized + 1] = sectionID
		end
	end
	for _, sectionID in ipairs(DEFAULT_SECTION_ORDER) do
		if not seen[sectionID] then
			seen[sectionID] = true
			normalized[#normalized + 1] = sectionID
		end
	end
	return normalized
end

function FriendsUI:GetFriendTabOrder()
	local db = GetDB()
	return self:NormalizeFriendTabOrder(db and db.modernFriendTabOrder)
end

function FriendsUI:GetSideTabPosition()
	local db = GetDB()
	return db and db.modernSideTabPosition == "left" and "left" or "right"
end

function FriendsUI:GetSideTabFitInset()
	return MODERN_THEMED_SIDE_TAB_WIDTH + math.max(0, self:GetNavigationTabOffsetX(true))
end

function FriendsUI:SetSideTabPosition(position)
	SetDBValue("modernSideTabPosition", position == "left" and "left" or "right")
	self:RefreshFriendTabSettings()
	local msuf = self.currentTheme == "msuf" and BFL:GetModule("MSUFSkin")
	if msuf and BetterFriendsFrame then msuf:RefreshMainWindow(BetterFriendsFrame) end
	local frameSettings = BFL:GetModule("FrameSettings")
	if frameSettings and frameSettings.db then frameSettings:ApplyClamping() end
	local settings = BFL:GetModule("Settings")
	if settings and settings.RefreshVisibleWindowAnchor then settings:RefreshVisibleWindowAnchor() end
	self:RefreshRaidInfoFrameAnchor()
	self:RefreshAuxiliaryWindowAnchors()
end

function FriendsUI:SetFriendTabOrder(order)
	SetDBValue("modernFriendTabOrder", self:NormalizeFriendTabOrder(order))
	self:RefreshFriendTabSettings()
end

function FriendsUI:MoveFriendTab(fromIndex, toIndex)
	local order = self:GetFriendTabOrder()
	fromIndex = tonumber(fromIndex)
	toIndex = tonumber(toIndex)
	if not (fromIndex and toIndex and order[fromIndex]) then
		return false
	end
	toIndex = math.max(1, math.min(#order, toIndex))
	local sectionID = table.remove(order, fromIndex)
	table.insert(order, toIndex, sectionID)
	self:SetFriendTabOrder(order)
	return true
end

function FriendsUI:IsFriendTabVisible(sectionID)
	if not SECTION_BY_ID[sectionID] then
		return false
	end
	local db = GetDB()
	local visibility = db and db.modernFriendTabVisibility
	return type(visibility) ~= "table" or visibility[sectionID] ~= false
end

function FriendsUI:SetFriendTabVisible(sectionID, visible)
	if not SECTION_BY_ID[sectionID] then
		return false
	end
	local db = GetDB()
	local visibility = CopyMap(db and db.modernFriendTabVisibility)
	visibility[sectionID] = visible == true
	SetDBValue("modernFriendTabVisibility", visibility)
	self:RefreshFriendTabSettings()
	return true
end

function FriendsUI:IsFriendTabPopulatedOnly(sectionID)
	if not POPULATED_ONLY_SECTIONS[sectionID] then
		return false
	end
	local db = GetDB()
	local settings = db and db.modernFriendTabPopulatedOnly
	return type(settings) == "table" and settings[sectionID] == true
end

function FriendsUI:SetFriendTabPopulatedOnly(sectionID, enabled)
	if not POPULATED_ONLY_SECTIONS[sectionID] then
		return false
	end
	local db = GetDB()
	local settings = CopyMap(db and db.modernFriendTabPopulatedOnly)
	settings[sectionID] = enabled == true
	SetDBValue("modernFriendTabPopulatedOnly", settings)
	self:RefreshFriendTabSettings()
	return true
end

function FriendsUI:GetFriendTabSettingsEntries()
	local L = GetL()
	local entries = {}
	for _, sectionID in ipairs(self:GetFriendTabOrder()) do
		local definition = SECTION_BY_ID[sectionID]
		entries[#entries + 1] = {
			id = sectionID,
			key = sectionID,
			label = L[definition.labelKey] or sectionID,
			activeAtlas = definition.activeAtlas,
			inactiveAtlas = definition.inactiveAtlas,
			customTexture = definition.customTexture,
			fallback = definition.fallback,
		}
	end
	return entries
end

function FriendsUI:GetSectionForLegacyTabs(bottomTab, topTab)
	bottomTab = tonumber(bottomTab) or 1
	topTab = tonumber(topTab) or 1
	if bottomTab == 2 then
		return "who"
	elseif bottomTab == 3 then
		return "raid"
	elseif bottomTab == 4 then
		return "quick_join"
	elseif topTab == 2 then
		return "recent_allies"
	elseif topTab == 3 then
		return "recruit_a_friend"
	elseif topTab == 4 then
		return "guild"
	end
	return "friends"
end

function FriendsUI:GetSectionForSocialTab(tabType)
	local tab = _G.SocialUITabType
	if not tab then
		return nil
	end
	local mapping = {
		[tab.Friends] = "friends",
		[tab.RecentAllies] = "recent_allies",
		[tab.QuickJoin] = "quick_join",
		[tab.FriendRequests] = "friend_requests",
		[tab.RecruitAFriend] = "recruit_a_friend",
		[tab.RaidList] = "raid",
	}
	return mapping[tabType]
end

function FriendsUI:GetSocialTabForSection(sectionID)
	local tab = _G.SocialUITabType
	if not tab then
		return nil
	end
	local mapping = {
		friends = tab.Friends,
		recent_allies = tab.RecentAllies,
		quick_join = tab.QuickJoin,
		friend_requests = tab.FriendRequests,
		recruit_a_friend = tab.RecruitAFriend,
		raid = tab.RaidList,
	}
	return mapping[sectionID]
end

function FriendsUI:GetFriendTabAvailabilityReason(sectionID)
	if sectionID == "quick_join" and BFL.GetQuickJoinGroupFinderAccess then
		local canUse, reason = BFL.GetQuickJoinGroupFinderAccess()
		if not canUse and not BFL:IsSecret(reason) and type(reason) == "string" and reason ~= "" then
			return reason
		end
	end
end

function FriendsUI:GetCapabilities()
	local friendsDisabled = BFL:IsGameRuleActive("IngameFriendsListDisabled")
	local bnetSupported = not BFL.IsBattleNetFriendsListSupported or BFL.IsBattleNetFriendsListSupported()
	local bnetEnabled = not BFL.IsBattleNetFriendsListEnabled or BFL.IsBattleNetFriendsListEnabled()
	local recentEnabled = false
	if BFL.IsMainline and C_RecentAllies and not friendsDisabled then
		if C_RecentAllies.IsSystemEnabled then
			local ok, enabled = pcall(C_RecentAllies.IsSystemEnabled)
			recentEnabled = ok and not BFL:IsSecret(enabled) and enabled == true
		elseif C_RecentAllies.IsRecentAlliesEnabled then
			local ok, enabled = pcall(C_RecentAllies.IsRecentAlliesEnabled)
			recentEnabled = ok and not BFL:IsSecret(enabled) and enabled == true
		end
	end
	local quickJoinEnabled = BFL.IsSocialQueueSupported and BFL.IsSocialQueueSupported()
	if quickJoinEnabled and BFL.IsSocialQueueEnabled then
		quickJoinEnabled = BFL.IsSocialQueueEnabled()
	end
	local rafEnabled = BFL.IsRAFSystemSupported and BFL.IsRAFSystemSupported()
	if rafEnabled and BFL.IsRAFSystemEnabled then
		rafEnabled = BFL.IsRAFSystemEnabled()
	end
	local rafPreviewEnabled = BFL.IsRAFPreviewActive and BFL:IsRAFPreviewActive()
	local WhoFrame = BFL:GetModule("WhoFrame")
	local whoEnabled = WhoFrame and WhoFrame.IsAvailable and WhoFrame:IsAvailable()
	return {
		-- The Friends section also contains character friends and must remain
		-- reachable when Battle.net friends are unavailable.
		friends = not friendsDisabled,
		recent_allies = recentEnabled,
		quick_join = not friendsDisabled
			and not BFL:IsGameRuleActive("DisableQuickJoin")
			and quickJoinEnabled == true,
		friend_requests = not friendsDisabled and bnetSupported and bnetEnabled,
		recruit_a_friend = not friendsDisabled and (rafPreviewEnabled == true or rafEnabled == true),
		raid = BFL.IsMainline == true and not friendsDisabled and not self:AreRaidGroupsDisabled()
			and BFL.IsRaidListSupported() and BFL.IsRaidListEnabled(),
		guild = not friendsDisabled and (BFL.IsGuildTabEnabled and BFL:IsGuildTabEnabled() or false),
		who = not friendsDisabled and whoEnabled == true,
	}
end

function FriendsUI:AreRaidGroupsDisabled()
	return BFL:IsGameRuleActive("DisableRaidGroups")
end

function FriendsUI:OnGameRulesChanged()
	self.navigationDirty = true
	-- Selecting another section may hide a secure Raid descendant. Defer the
	-- entire navigation transaction; event handlers must never touch it in combat.
	if InCombatLockdown and InCombatLockdown() then
		self.pendingNavigationRefresh = true
		return
	end
	if BFL:IsGameRuleActive("IngameFriendsListDisabled")
		and BetterFriendsFrame
		and BetterFriendsFrame:IsShown()
	then
		BetterFriendsFrame:Hide()
	end
	if BetterFriendsFrame and BetterFriendsFrame:IsShown() then
		self:RefreshNavigation()
		local selected = self:GetSelectedSection()
		if not self:IsSectionAvailable(selected) then
			self:SelectSection(self:BuildAvailableSectionIDs()[1] or "friends")
		end
	end

	local Settings = BFL:GetModule("Settings")
	if Settings and Settings.RefreshGuildTabVisibility then
		Settings:RefreshGuildTabVisibility()
	end
	local RecentAllies = BFL:GetModule("RecentAllies")
	if RecentAllies and RecentAllies.Refresh and BetterFriendsFrame
		and BetterFriendsFrame.RecentAlliesFrame
		and BetterFriendsFrame.RecentAlliesFrame:IsShown()
	then
		RecentAllies:Refresh(
			BetterFriendsFrame.RecentAlliesFrame,
			ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition
		)
	end
end

function FriendsUI:ShouldShowSection(sectionID, capabilities, counts)
	capabilities = capabilities or self:GetCapabilities()
	if capabilities[sectionID] ~= true then
		return false
	end
	if not self:IsModernActive() then
		return true
	end
	if sectionID == "friend_requests" and self.temporaryRequests then return true end
	if not self:IsFriendTabVisible(sectionID) then
		return false
	end
	if self:IsFriendTabPopulatedOnly(sectionID) then
		local count = counts and counts[sectionID]
		if count == nil then
			count = self:GetSectionCount(sectionID)
		end
		return (tonumber(count) or 0) > 0
	end
	return true
end

function FriendsUI:BuildAvailableSectionIDs(capabilities, counts)
	capabilities = capabilities or self:GetCapabilities()
	local result = {}
	local order = self:IsModernActive() and self:GetFriendTabOrder() or DEFAULT_SECTION_ORDER
	for _, sectionID in ipairs(order) do
		if self:ShouldShowSection(sectionID, capabilities, counts) then
			result[#result + 1] = sectionID
		end
	end
	return result
end

function FriendsUI:IsSectionAvailable(sectionID)
	local capabilities = self:GetCapabilities()
	return self:ShouldShowSection(sectionID, capabilities)
end

local function RestoreFrameState(state, restoreShown)
	if not state or not IsLayoutFrame(state[1]) then
		return
	end
	local frame, parent, width, height, shown, alpha, frameLevel, pointCount = unpack(state, 1, 8)
	frame:SetParent(parent)
	frame:ClearAllPoints()
	for index = 9, 8 + pointCount * 5, 5 do
		frame:SetPoint(unpack(state, index, index + 4))
	end
	if pointCount <= 1 and width and height and width > 0 and height > 0 then
		frame:SetSize(width, height)
	end
	frame:SetAlpha(alpha or 1)
	if frameLevel then
		frame:SetFrameLevel(frameLevel)
	end
	if restoreShown then
		SafeShow(frame, shown)
	end
end

function FriendsUI:GetSideTabIconAnchorOffsets(tab, definition, hasCount)
	local offsetX = definition and definition.iconOffsetX or -2
	local offsetY = 0
	if tab and type(tab.GetIconAnchorOffsetsForTabArt) == "function" then
		local ok, nativeX, nativeY = pcall(tab.GetIconAnchorOffsetsForTabArt, tab)
		if ok and type(nativeX) == "number" and type(nativeY) == "number" then
			offsetX = nativeX
			offsetY = nativeY
		end
	end
	if hasCount then
		offsetY = offsetY + 5
	end
	if self:GetSideTabPosition() == "left" then offsetX = -offsetX end
	return offsetX, offsetY
end

function FriendsUI:AnchorSideTabContents(tab, definition, pressed)
	local palette, themed = self:GetModernThemeColors()
	local flat = (themed and not palette.preserveNativeSideTabs) or self.currentTheme == "elvui"
	local hasCount = tab.Count and tab.Count:IsShown()
	local x, y = 0, hasCount and 5 or 0
	if not flat then x, y = self:GetSideTabIconAnchorOffsets(tab, definition, hasCount) end
	local icon = GetSideTabIcon(tab)
	if icon then
		icon:ClearAllPoints()
		icon:SetPoint("CENTER", tab, "CENTER", x + (pressed and 1 or 0), y - (pressed and 1 or 0))
	end
	if tab.Count then
		tab.Count:ClearAllPoints()
		tab.Count:SetPoint("BOTTOM", tab, "BOTTOM", flat and 0 or (self:GetSideTabPosition() == "left" and 2 or -2), 6)
	end
end

function FriendsUI:IsStoryRaidActive()
	if not (DifficultyUtil and DifficultyUtil.InStoryRaid) then
		return false
	end
	local ok, active = pcall(DifficultyUtil.InStoryRaid)
	return ok and active == true
end

function FriendsUI:IsStoryRaidTabOverrideEnabled()
	return self.storyRaidTabOverrideEnabled == true
end

function FriendsUI:IsStoryRaidTabRestricted()
	return self:IsStoryRaidActive() and not self:IsStoryRaidTabOverrideEnabled()
end

function FriendsUI:RefreshStoryRaidTabState()
	if not BetterFriendsFrame or not BetterFriendsFrame:IsShown() then
		self.navigationDirty = true
		return
	end

	local restricted = BetterFriendsFrame_UpdateRaidTabState and BetterFriendsFrame_UpdateRaidTabState()
	if restricted == nil then
		restricted = self:IsStoryRaidTabRestricted()
	end

	if restricted and self:GetSelectedSection() == "raid" then
		local fallbackSection = self:BuildAvailableSectionIDs()[1] or "friends"
		self:SelectSection(fallbackSection ~= "raid" and fallbackSection or "friends")
	else
		self:RefreshNavigation()
	end
	return restricted
end

function FriendsUI:SetStoryRaidTabOverrideEnabled(enabled)
	self.storyRaidTabOverrideEnabled = enabled == true
	self:RefreshStoryRaidTabState()
	return self.storyRaidTabOverrideEnabled
end

function FriendsUI:GetQuickJoinCount()
	local QuickJoin = BFL:GetModule("QuickJoin")
	if QuickJoin and QuickJoin.GetAllGroups then
		local ok, groups = pcall(QuickJoin.GetAllGroups, QuickJoin)
		if ok and type(groups) == "table" then
			return #groups
		end
	end
	if C_SocialQueue and C_SocialQueue.GetAllGroups then
		local ok, groups = pcall(C_SocialQueue.GetAllGroups)
		if ok and type(groups) == "table" then
			return #groups
		end
	end
	return 0
end

function FriendsUI:GetSectionCount(sectionID, inviteCount, quickJoinCount)
	if sectionID == "friend_requests" then
		return inviteCount == nil and GetFriendInviteCount() or inviteCount
	elseif sectionID == "quick_join" then
		return quickJoinCount == nil and self:GetQuickJoinCount() or quickJoinCount
	end
	return 0
end

function FriendsUI:ShouldStartRequestGlow(newInvite, selectedSection)
	return newInvite == true and (selectedSection or self.selectedSection) ~= "friend_requests"
end

function FriendsUI:GetNavigationTabOffsetX(themed)
	if self.currentTheme == "elvui" then return 2 end
	if not themed then return 0 end
	-- Align the Atrocity tab edge with the outer frame edge.
	if self.currentTheme == "atrocity" then return 0 end
	if self.currentTheme == "msuf" then return 0 end
	return MODERN_THEMED_SIDE_TAB_OFFSET_X
end

function FriendsUI:RenderSettingsNavigationTab(tab, sectionID, count, selected)
	local definition = SECTION_BY_ID[sectionID]
	local palette, themed = self:GetModernThemeColors()
	local skinSideTabs = themed and not palette.preserveNativeSideTabs
	self:UpdateSideTabContents(tab, definition, count, selected, skinSideTabs)
	tab.BFL_RequestGlowActive = sectionID == "friend_requests" and count > 0 and not selected
	ApplyModernSideTabTheme(tab, skinSideTabs and palette or MODERN_BLIZZARD_THEME_COLORS, skinSideTabs, selected)
	self:ApplySideTabDirection(tab)
	self:AnchorSideTabContents(tab, definition)
	-- The themed button renderer can hide regions it considers chrome.
	-- Paint the preview icon above the tab shell using the same section art.
	local icon = GetSideTabIcon(tab)
	if icon then
		ApplySectionIcon(icon, definition, selected)
		icon:SetDrawLayer("OVERLAY", 4)
		icon:Show()
	end
	ApplyThemedFontColor(tab, tab.Count, palette.accent, skinSideTabs)
	if tab.HighlightTexture then
		tab.HighlightTexture:Hide()
	end
end

function FriendsUI:RefreshNavigation()
	if not BetterFriendsFrame or not BetterFriendsFrame:IsShown() then
		self.navigationDirty = true
		return false
	end
	self.navigationDirty = nil
	if not self:IsModernActive() or not self.root then
		return
	end
	self:HideLegacyTabs()
	local capabilities = self:GetCapabilities()
	local counts = {
		friend_requests = self:GetSectionCount("friend_requests"),
		quick_join = self:GetSectionCount("quick_join"),
	}
	local availableSections = self:BuildAvailableSectionIDs(capabilities, counts)
	self:CreateNavigationTabs(availableSections)
	local visibleSections = {}
	for _, sectionID in ipairs(availableSections) do
		visibleSections[sectionID] = true
	end
	local L = GetL()
	local palette, themed = self:GetModernThemeColors()
	local skinSideTabs = themed and not palette.preserveNativeSideTabs
	local storyRaidRestricted = self:IsStoryRaidTabRestricted()
	for _, definition in ipairs(SECTION_DEFINITIONS) do
		local tab = definition.tab
		if tab then
			local available = visibleSections[definition.id] == true
			local disabledByStoryRaid = definition.id == "raid" and available and storyRaidRestricted
			local enabled = available and not disabledByStoryRaid
			tab.tooltipText = L[definition.labelKey] or definition.id
			tab.disabledReason = disabledByStoryRaid
				and (DIFFICULTY_LOCKED_REASON_STORY_RAID or L.FRIENDS_UI_RAID_STORY_DISABLED or "Unavailable during a Story raid.")
				or nil
			tab:SetEnabled(enabled)
			tab:SetShown(available)
			local selected = enabled and self.selectedSection == definition.id
			self:UpdateSideTabContents(tab, definition, counts[definition.id] or 0, selected, skinSideTabs)
			local icon = GetSideTabIcon(tab)
			if icon and disabledByStoryRaid then
				icon:SetDesaturated(true)
			end
		end
	end
	self:LayoutNavigationTabs(availableSections, skinSideTabs)
	local frameSettings = BFL:GetModule("FrameSettings")
	if frameSettings and frameSettings.db then frameSettings:ApplyClamping() end
	if
		self.selectedSection
		and not visibleSections[self.selectedSection]
		and availableSections[1]
		and not self.refreshingFriendTabSelection
	then
		self.refreshingFriendTabSelection = true
		self:SelectSection(availableSections[1])
		self.refreshingFriendTabSelection = false
		return
	end
	-- Navigation refreshes happen for counters, availability changes, and every
	-- Modern section switch. The frame palette and content geometry are already
	-- applied by ThemeManager/ApplyModernContentLayout; rerunning ApplyTheme here
	-- recursively laid out and re-skinned the whole visible UI for a tab update.
	self:RefreshModernSideTabSelection()
	local gamepad = BFL:GetModule("ForeverGamepad")
	if gamepad then gamepad:RequestRefresh(true) end
end

function FriendsUI:RefreshModernSideTabSelection()
	if not (self:IsModernActive() and self.sideTabs) then
		return
	end

	local _, themed = self:GetModernThemeColors()
	local SkinEngine = themed and BFL:GetModule("SkinEngine") or nil
	local useSkinEngine = SkinEngine and SkinEngine.IsActive and SkinEngine:IsActive()

	-- LargeSideTabButtonTemplate handles MouseDown before BFL switches the
	-- section. Refresh the native selection and hover textures for every theme
	-- immediately afterwards. External skins such as ElvUI reuse those layers;
	-- without this final pass, a legacy top/bottom-tab update can leave a second
	-- side tab highlighted. Dark/Custom then refresh their managed backdrop too.
	for _, definition in ipairs(SECTION_DEFINITIONS) do
		local tab = definition.tab
		if tab then
			local selected = tab:IsEnabled() and self.selectedSection == definition.id
			if tab.SelectedTexture then
				tab.SelectedTexture:SetShown(selected)
			end
			if tab.HighlightTexture then
				tab.HighlightTexture:SetShown(tab:IsEnabled() and BFL:IsRegionMouseOver(tab))
			end
			local skinned = useSkinEngine and SkinEngine.SkinMSUFControl and SkinEngine:SkinMSUFControl(tab, "tab", selected)
			if useSkinEngine and not skinned then
				ApplySectionIcon(GetSideTabIcon(tab), definition, selected)
				tab.BFL_DarkManagedSelection = selected
				tab.BFL_DarkButtonStateKey = nil
				SkinEngine:ApplyButtonState(tab)
				if tab.BFL_DarkBackdrop then
					tab.BFL_DarkBackdrop:Show()
				end
			end
		end
	end
end

function FriendsUI:RefreshFriendTabSettings()
	if not self:IsModernActive() or not self.sideTabs then
		return
	end
	self:RefreshNavigation()
end

function FriendsUI:StartRequestGlow()
	local definition = SECTION_BY_ID.friend_requests
	local tab = definition and definition.tab
	if not tab or self.selectedSection == "friend_requests" then
		return
	end
	tab.BFL_RequestGlowActive = true
	local palette, themed = self:GetModernThemeColors()
	if themed and not palette.preserveNativeSideTabs and tab.ThemeGlowAnimation then
		SetModernSideTabGlowTheme(tab, palette, true)
	elseif tab.SetTabGlowAnimationPlaying then
		tab:SetTabGlowAnimationPlaying(true)
	elseif tab.TabGlowAnimation and tab.TabGlowAnimation.Play then
		tab.TabGlowAnimation:Play()
	end
end

function FriendsUI:StopRequestGlow()
	local definition = SECTION_BY_ID.friend_requests
	local tab = definition and definition.tab
	if not tab then
		return
	end
	tab.BFL_RequestGlowActive = nil
	if tab.SetTabGlowAnimationPlaying then
		tab:SetTabGlowAnimationPlaying(false)
	elseif tab.TabGlowAnimation and tab.TabGlowAnimation.Stop then
		tab.TabGlowAnimation:Stop()
	end
	if tab.ThemeGlowAnimation and tab.ThemeGlowAnimation.Stop then
		tab.ThemeGlowAnimation:Stop()
	end
	if tab.ThemeGlow then
		tab.ThemeGlow:Hide()
	end
end

function FriendsUI:RefreshBattleTag(frame, allowHidden)
	frame = frame or BetterFriendsFrame
	local header = frame and frame.FriendsTabHeader
	local bnetFrame = header and header.BattlenetFrame
	local tag = bnetFrame and bnetFrame.Tag
	if not tag then return false end
	if not allowHidden and not frame:IsShown() then
		self.battleTagDirty = true
		return false
	end
	self.battleTagDirty = nil

	local _, themed = self:GetModernThemeColors()
	local text, battleTag, previewBattleTag = BFL.FrameInitializer:GetBattleTagDisplay(self:IsModernActive() and themed)
	self.battleTag = battleTag

	local bar = self.root and self.root.BattleNetBar
	if bar then
		local hasCopy = self:IsModernActive() and battleTag and battleTag ~= ""
		local useNative = hasCopy and bar.NativeCopyBattleTagButton and not previewBattleTag and BNConnected()
		SafeShow(bar.NativeCopyBattleTagButton, useNative)
		SafeShow(bar.CopyBattleTagButton, hasCopy and not useNative)
	end

	tag:SetText(text)
	self:LayoutBattleTagText(frame, bnetFrame)
	if not bnetFrame.bflBattleTagSizeHook then
		bnetFrame:HookScript("OnSizeChanged", function()
			if frame:IsShown() then self:LayoutBattleTagText(frame, bnetFrame) end
		end)
		bnetFrame.bflBattleTagSizeHook = true
	end
	return text ~= ""
end

function FriendsUI:CopyBattleTag()
	local streamer = BFL.StreamerMode or BFL:GetModule("StreamerMode")
	if streamer and streamer.IsActive and streamer:IsActive() then return end
	if not self:RefreshBattleTag() then return end
	local value = self.battleTag
	if not value or value == "" then
		return
	end
	local Changelog = BFL:GetModule("Changelog")
	if Changelog and Changelog.ShowCopyDialog then
		Changelog:ShowCopyDialog(value, GetL().FRIENDS_UI_COPY_BATTLETAG or "Copy BattleTag")
	end
end

function FriendsUI:RefreshSortButtonText()
	local button = self.root and self.root.FilterBar and self.root.FilterBar.SortButton
	if not button then
		return
	end
	local FriendsList = BFL:GetModule("FriendsList")
	local Registry = BFL:GetModule("FilterSortRegistry")
	local text = SORT or (SORT_BY or GetL().RAID_TOOLS_SORT_HEADER or "Sort"):gsub(":%s*$", "")
	if FriendsList and Registry and Registry.GetSorterIcon and Registry.FormatIcon then
		local primary = Registry:FormatIcon(Registry:GetSorterIcon(FriendsList.sortMode), 11)
		text = string.format("%s (%s", text, primary)
		if FriendsList.secondarySort and FriendsList.secondarySort ~= "none" then
			local secondary = Registry:FormatIcon(Registry:GetSorterIcon(FriendsList.secondarySort), 11)
			text = string.format("%s %s", text, secondary)
		end
		local tertiary = FriendsList:GetActiveTertiarySortMode()
		if tertiary ~= "none" then
			text = text .. " " .. Registry:FormatIcon(Registry:GetSorterIcon(tertiary), 11)
		end
		text = text .. ")"
	end
	local tableView = BFL:GetModule("TableView")
	if self:IsTableActive() and tableView then
		local layout = tableView:GetLayout("friends")
		local column = layout.sort and tableView:FindColumn("friends", layout.sort.id)
		if column then text = tableView:Title(column) .. (layout.sort.descending and " v" or " ^") end
	end
	if BFL.SetDropdownText then
		BFL.SetDropdownText(button, text)
	elseif button.SetText then
		button:SetText(text)
	end
	self:ConstrainModernDropdownText(button, 1)
end

local function ApplyBattleNetActionTheme(button, palette, themed)
	if not button then return end
	ApplyModernControlTheme(button, palette, themed)
	SetTextureDesaturated(button.Icon, themed)
	ApplyTextureColor(button.Icon, themed and OpaqueThemeColor(palette.accent) or MODERN_BLIZZARD_THEME_COLORS.control)
end

function FriendsUI:ApplyBattleNetHeaderTheme(bar, tagFrame, status, palette, themed)
	ApplyModernAtlasColor(bar.Background, palette.surface, themed)
	SafeShow(bar.Background, not themed)
	ApplyModernAtlasColor(tagFrame.Background, palette.control, themed)
	SafeShow(tagFrame.Background, not (themed and palette.transparentBattleNetBar))
	ApplyModernControlTheme(status, palette, themed)
	ApplyBattleNetActionTheme(bar.MenuButton, palette, themed)
	ApplyBattleNetActionTheme(bar.StyleSwitchButton, palette, themed)
	ApplyModernOwnedSurface(tagFrame, palette.control, themed and not palette.externalControls)
	local engine = themed and not palette.externalControls and BFL:GetModule("SkinEngine")
	if engine and engine.StyleBackdrop then
		engine:StyleBackdrop(tagFrame, palette.control, palette.border)
	end
	local copyColor = themed and MODERN_WHITE or MODERN_BLIZZARD_THEME_COLORS.control
	for _, button in ipairs({ bar.CopyBattleTagButton, bar.NativeCopyBattleTagButton }) do
		for _, texture in ipairs({ button.Icon, button.HighlightTexture or button:GetHighlightTexture() }) do
			SetTextureDesaturated(texture, themed)
			ApplyTextureColor(texture, copyColor)
		end
	end
end

function FriendsUI:GetSortMenuItems()
	local FriendsList = BFL:GetModule("FriendsList")
	local Registry = BFL:GetModule("FilterSortRegistry")
	if not FriendsList or not Registry then
		return nil
	end
	local L = GetL()
	local primary = {
		type = "submenu",
		text = L.SORT_PRIMARY_LABEL or "Primary sort",
		items = {},
	}
	local secondary = {
		type = "submenu",
		text = L.SORT_SECONDARY_LABEL or "Secondary sort",
		items = {
			{
				type = "radio",
				text = L.SORT_NONE or NONE or "None",
				value = "none",
				checked = function(value)
					return FriendsList.secondarySort == value
				end,
				func = function(value)
					FriendsList:SetSecondarySortMode(value)
					self:RefreshSortButtonText()
				end,
			},
		},
	}
	for _, sorter in ipairs(Registry:GetVisibleSorters()) do
		local sorterText = sorter.name
		if Registry.FormatIcon and sorter.icon then
			sorterText = Registry:FormatIcon(sorter.icon, 16) .. " " .. sorterText
		end
		primary.items[#primary.items + 1] = {
			type = "radio",
			text = sorterText,
			value = sorter.id,
			checked = function(value)
				return FriendsList.sortMode == value
			end,
			func = function(value)
				FriendsList:SetSortMode(value)
				self:RefreshSortButtonText()
			end,
		}
		if sorter.id ~= FriendsList.sortMode then
			secondary.items[#secondary.items + 1] = {
				type = "radio",
				text = sorterText,
				value = sorter.id,
				checked = function(value)
					return FriendsList.secondarySort == value
				end,
				func = function(value)
					FriendsList:SetSecondarySortMode(value)
					self:RefreshSortButtonText()
				end,
			}
		end
	end
	local menu = { primary, secondary }
	if FriendsList:IsTertiarySortEnabled() then
		local tertiary = { type = "submenu", text = L.SORT_TERTIARY_LABEL, items = {} }
		local function AddTertiaryItem(value, text)
			tertiary.items[#tertiary.items + 1] = {
				type = "radio",
				text = text,
				value = value,
				checked = function(id) return FriendsList:GetActiveTertiarySortMode() == id end,
				func = function(id) FriendsList:SetTertiarySortMode(id) end,
			}
		end
		AddTertiaryItem("none", L.SORT_NONE)
		for _, sorter in ipairs(Registry:GetVisibleSorters(FriendsList.sortMode, FriendsList.secondarySort)) do
			AddTertiaryItem(sorter.id, Registry:FormatIcon(sorter.icon, 16) .. " " .. sorter.name)
		end
		menu[#menu + 1] = tertiary
	end
	return menu
end

function FriendsUI:PopulateSortMenu(rootDescription)
	local items = self:GetSortMenuItems()
	if items and BFL.PopulateSimpleMenu then
		return BFL.PopulateSimpleMenu(rootDescription, items)
	end
	return false
end

function FriendsUI:OpenSortMenu(anchor)
	local items = self:GetSortMenuItems()
	if items and BFL.OpenSimpleContextMenu then
		return BFL.OpenSimpleContextMenu(anchor, "BFL_ModernSortMenu", items)
	end
	return false
end

local function GetInviteInfo(index)
	if BFL.MockFriendInvites and BFL.MockFriendInvites.enabled then
		return BFL.MockFriendInvites.invites[index]
	end
	if BFL.GetBNetFriendInviteInfo then
		return BFL.GetBNetFriendInviteInfo(index)
	end
	if BNGetFriendInviteInfo then
		return BNGetFriendInviteInfo(index)
	end
	return nil
end

function FriendsUI:NormalizeInvite(index)
	local ok, raw, accountName, isBattleTag, creationTimestamp = pcall(GetInviteInfo, index)
	if not ok or BFL:IsSecret(raw) then return nil end
	local function Safe(value, expectedType, fallback)
		if BFL:IsSecret(value) or type(value) ~= expectedType then return fallback end
		if expectedType == "number" and (value ~= value or value == math.huge or value == -math.huge) then return fallback end
		return value
	end
	if type(raw) == "table" then
		local inviteID = Safe(raw.inviteID, "number") or Safe(raw.id, "number")
		if not inviteID then return nil end
		return {
			inviteIndex = index,
			inviteID = inviteID,
			accountName = Safe(raw.accountName, "string") or Safe(raw.name, "string") or UNKNOWN,
			friendLevel = Safe(raw.friendLevel, "number"),
			creationTimestamp = Safe(raw.creationTimestamp, "number") or Safe(raw.createdAt, "number"),
		}
	end
	local inviteID = Safe(raw, "number")
	if inviteID == nil then
		return nil
	end
	local friendLevel = Safe(isBattleTag, "boolean")
	local levels = Enum and Enum.BattleNetFriendLevel
	if friendLevel ~= nil and levels then
		friendLevel = friendLevel and levels.BattleTag or levels.RealID
	end
	return {
		inviteIndex = index,
		inviteID = inviteID,
		accountName = Safe(accountName, "string", UNKNOWN),
		friendLevel = friendLevel,
		creationTimestamp = Safe(creationTimestamp, "number"),
	}
end

function FriendsUI:GetFriendLevelLabel(friendLevel)
	local L = GetL()
	if BFL:IsSecret(friendLevel) then return UNKNOWN or "" end
	local level = Enum and Enum.BattleNetFriendLevel
	if level then
		if level.RealID ~= nil and friendLevel == level.RealID then
			return L.FRIENDS_UI_REQUEST_REAL_ID or "Real ID"
		elseif level.BattleTag ~= nil and friendLevel == level.BattleTag then
			return L.FRIENDS_UI_REQUEST_BATTLETAG or "BattleTag"
		elseif level.Title ~= nil and friendLevel == level.Title then
			return L.FRIENDS_UI_REQUEST_TITLE or "World of Warcraft"
		end
	end
	if not level and (friendLevel == false or friendLevel == 0) then
		return L.FRIENDS_UI_REQUEST_REAL_ID or "Real ID"
	elseif not level and friendLevel == true then
		return L.FRIENDS_UI_REQUEST_BATTLETAG or "BattleTag"
	end
	return UNKNOWN or ""
end

function FriendsUI:IsRealIDInvite(friendLevel)
	if BFL:IsSecret(friendLevel) then return false end
	local level = Enum and Enum.BattleNetFriendLevel
	if level then return level.RealID ~= nil and friendLevel == level.RealID end
	return friendLevel == false or friendLevel == 0
end

function FriendsUI:IsTitleInvite(friendLevel)
	if BFL:IsSecret(friendLevel) then return false end
	local level = Enum and Enum.BattleNetFriendLevel
	return level ~= nil and level.Title ~= nil and friendLevel == level.Title
end

function FriendsUI:RemoveMockInvite(inviteID, accepted)
	local mockInvites = BFL.MockFriendInvites
	if not (mockInvites and mockInvites.enabled) then
		return false
	end
	for index, invite in ipairs(mockInvites.invites or {}) do
		if invite.inviteID == inviteID then
			table.remove(mockInvites.invites, index)
			return true
		end
	end
	return false
end

local function DeclineRequest(self, button, inviteID, inviteIndex, isMock)
	if button.inviteID ~= inviteID then return end
	if isMock then
		if self:RemoveMockInvite(inviteID, false) then self:RefreshRequests() end
	elseif BNDeclineFriendInvite and BFL.Compat.ResolveBNetFriendInvite(inviteIndex, inviteID) then
		BNDeclineFriendInvite(inviteID)
		self:ScheduleRequestsRefresh(false)
	end
end

function FriendsUI:OpenRequestDeclineMenu(button)
	if not (button and button.inviteID and BFL.OpenSimpleContextMenu) then
		return
	end
	local inviteID, inviteIndex = button.inviteID, button.inviteIndex
	local isMock = BFL.MockFriendInvites and BFL.MockFriendInvites.enabled
	local items = {
		{
			text = BFL.L.DECLINE or DECLINE or "Decline",
			func = function()
				DeclineRequest(self, button, inviteID, inviteIndex, isMock)
			end,
		},
	}
	if not isMock then
		items[#items + 1] = {
			text = REPORT_PLAYER or "Report Player",
			func = function()
				if button.inviteID == inviteID then
					BFL.Compat.ReportBNetFriendInvite(inviteIndex, inviteID)
				end
			end,
		}
		if BFL.CanBlockBNetFriendInviteByIndex(inviteIndex, inviteID) then
			items[#items + 1] = {
				text = BLOCK_INVITES or "Block Invites",
				destructive = true,
				func = function()
					if button.inviteID == inviteID and BFL.CanBlockBNetFriendInviteByIndex(inviteIndex, inviteID) and BFL.SetBNetBlocked then
						BFL.SetBNetBlocked(inviteID, true)
					end
				end,
			}
		end
	end
	BFL.OpenSimpleContextMenu(button, "BFL_ModernFriendRequestDeclineDropdown", items)
end

local function InitializeScaledRequestMenuElement(description)
	if description and description.AddInitializer and SocialUIUtil
		and SocialUIUtil.InitializeUserScaledDropdownButton
	then
		description:AddInitializer(SocialUIUtil.InitializeUserScaledDropdownButton)
	end
end

function FriendsUI:SetupRequestDeclineButton(declineButton)
	if not declineButton or declineButton._bflRequestMenuInitialized then
		return
	end
	declineButton._bflRequestMenuInitialized = true

	if not declineButton.SetupMenu then
		declineButton:SetScript("OnClick", function(button)
			self:OpenRequestDeclineMenu(button)
		end)
		return
	end

	declineButton:SetupMenu(function(dropdown, rootDescription)
		if rootDescription.SetTag then
			rootDescription:SetTag("MENU_FRIEND_REQUESTS_DECLINE")
		end

		local inviteID, inviteIndex = dropdown.inviteID, dropdown.inviteIndex
		local isMock = BFL.MockFriendInvites and BFL.MockFriendInvites.enabled
		local decline = rootDescription:CreateButton(DECLINE or BFL.L.DECLINE or "Decline", function()
			if StaticPopup_Hide then
				StaticPopup_Hide("CONFIRM_BLOCK_INVITES")
			end
			DeclineRequest(self, dropdown, inviteID, inviteIndex, isMock)
		end)
		InitializeScaledRequestMenuElement(decline)

		if isMock then
			return
		end

		local report = rootDescription:CreateButton(REPORT_PLAYER or "Report Player", function()
			if dropdown.inviteID == inviteID then
				BFL.Compat.ReportBNetFriendInvite(inviteIndex, inviteID)
			end
		end)
		InitializeScaledRequestMenuElement(report)

		local modeSupportsStaticPopups = not (C_Glue and C_Glue.IsOnGlueScreen and C_Glue.IsOnGlueScreen())
		if modeSupportsStaticPopups and BFL.CanBlockBNetFriendInviteByIndex(inviteIndex, inviteID) then
			local createButton = BFL.CreateMenuButton or function(root, text, callback)
				return root:CreateButton(text, callback)
			end
			local block = createButton(rootDescription, BLOCK_INVITES or "Block Invites", function()
				if dropdown.inviteID ~= inviteID then return end
				local currentInviteInfo = BFL.Compat.ResolveBNetFriendInvite(inviteIndex, inviteID)
				if not currentInviteInfo or not BFL.CanBlockBNetFriendInvite(currentInviteInfo.friendLevel) then return end
				local accountName = currentInviteInfo.accountName
				if StaticPopup_Show then
					if BFL:IsSecret(accountName) or type(accountName) ~= "string" or accountName == "" then return end
					local privacy = BFL.StreamerMode
					if currentInviteInfo and privacy and privacy.GetRequestDisplayName then
						accountName = privacy:GetRequestDisplayName(accountName, currentInviteInfo.friendLevel)
					end
					StaticPopup_Show("CONFIRM_BLOCK_INVITES", accountName, nil, inviteID)
				elseif BFL.SetBNetBlocked then
					BFL.SetBNetBlocked(inviteID, true)
				end
			end, { destructive = true })
			InitializeScaledRequestMenuElement(block)
		end
	end)
end

function FriendsUI:GetContactChrome(sectionID)
	return CONTACT_CHROME[sectionID] or {}
end

function FriendsUI:IsSimpleModeEnabled()
	local db = GetDB()
	return db and db.simpleMode == true
end

function FriendsUI:IsSimpleModeContactSection(sectionID)
	return self:IsSimpleModeEnabled() and (sectionID == "friends" or sectionID == "recent_allies")
end

function FriendsUI:ShouldShowSimpleModeSearch(sectionID)
	if not self:IsSimpleModeContactSection(sectionID) then
		return false
	end
	local db = GetDB()
	return not db or db.simpleModeShowSearch ~= false
end

function FriendsUI:DoesSimpleModeHideFilterBar(sectionID)
	-- Legacy Simple Mode compacts the Contacts surface, while directory tools
	-- such as Who and Guild keep their own task-specific controls available. A
	-- user-enabled compact search keeps only the shared search row.
	return self:IsSimpleModeContactSection(sectionID) and not self:ShouldShowSimpleModeSearch(sectionID)
end

function FriendsUI:PerformContactAction()
	local chrome = self:GetContactChrome(self.selectedSection or "friends")
	if chrome.action == "quick_join" then
		local QuickJoin = BFL:GetModule("QuickJoin")
		if QuickJoin and QuickJoin.JoinQueue then
			QuickJoin:JoinQueue()
		end
	elseif chrome.action == "add_friend" then
		BFL.ShowAddFriendDialog()
	elseif chrome.action == "guild_actions" and _G.BFL_GuildFrame_ShowActionsMenu then
		_G.BFL_GuildFrame_ShowActionsMenu(self.root and self.root.BottomActionBar.AddFriendButton)
	end
end

function FriendsUI:ApplyFriendsRestrictionState(sectionID)
	if not (self.root and BetterFriendsFrame) then
		return false
	end

	local restricted = FRIENDS_RESTRICTED_SECTIONS[sectionID] == true and AreFriendsDisabled()
	local label = self.root.FriendsDisabledText
	if label then
		if restricted then
			local definition = SECTION_BY_ID[sectionID]
			local tabName = definition and (GetL()[definition.labelKey] or definition.id) or ""
			label:SetText(SOCIAL_TAB_UNAVAILABLE and SOCIAL_TAB_UNAVAILABLE:format(tabName) or tabName)
		end
		label:SetShown(restricted)
	end

	if not restricted then
		return false
	end

	local frame = BetterFriendsFrame
	if sectionID == "friends" then
		SafeShow(frame.ScrollFrame, false)
		SafeShow(frame.MinimalScrollBar, false)
	elseif sectionID == "recent_allies" then
		SafeShow(frame.RecentAlliesFrame, false)
	elseif sectionID == "quick_join" then
		SafeShow(frame.QuickJoinFrame, false)
	elseif sectionID == "friend_requests" then
		SafeShow(self.root.RequestsFrame, false)
	elseif sectionID == "recruit_a_friend" then
		SafeShow(frame.RecruitAFriendFrame, false)
		SafeShow(frame.RecruitmentButton, false)
	end
	return true
end

local function SetModernHeaderHeight(button, height)
	if not button then
		return
	end
	button:SetHeight(height)
	for _, key in ipairs({ "Left", "Middle", "Right" }) do
		local texture = button[key]
		if texture then
			texture:SetHeight(height)
		end
	end
end

local function ApplyModernDirectoryHeaderVisual(button)
	if not button then
		return
	end
	for _, key in ipairs({ "Left", "Middle", "Right", "Background" }) do
		SafeShow(button[key], false)
	end
	if button.NineSlice then
		button.NineSlice:Hide()
	end
	if not button.BFL_ModernHeaderBackground then
		local texture = button:CreateTexture(nil, "BACKGROUND", nil, -1)
		texture:SetAllPoints()
		ApplyAtlasTexture(texture, "common-button-list-collapseExpand")
		button.BFL_ModernHeaderBackground = texture
	end
	local palette, themed = FriendsUI:GetModernThemeColors()
	ApplyModernAtlasColor(button.BFL_ModernHeaderBackground, palette.surface, themed)
	button.BFL_ModernHeaderBackground:SetAlpha(1)
	button.BFL_ModernHeaderBackground:Show()
	button.BFL_ModernHeaderTone = themed and true or nil
	SafeShow(button.BFL_DarkBackdrop, false)
end

function FriendsUI:StyleModernWhoHeader(button)
	SetModernHeaderHeight(button, MODERN_DIRECTORY_HEADER_HEIGHT)
	if button and self.currentTheme == "elvui" then
		local skin = BFL:GetModule("ElvUISkin")
		if skin and skin:SkinOwnedDirectoryHeader(button) then return end
	end
	ApplyModernDirectoryHeaderVisual(button)
end

function FriendsUI:GetRealIDWarningBackgroundColor(palette, theme)
	return ResolveRealIDWarningBackground(palette, theme or self.currentTheme or "blizzard")
end

function FriendsUI:GetModernScrollBarLeftInset()
	return MODERN_SCROLL_BOX_RIGHT_INSET - self:GetModernScrollBarGap()
end

function FriendsUI:GetModernScrollBoxRightInset()
	return MODERN_SCROLL_BOX_RIGHT_INSET
end

function FriendsUI:GetModernScrollBarGap()
	return self.currentTheme == "msuf" and MODERN_MSUF_SCROLL_BAR_GAP or MODERN_SCROLL_BAR_GAP
end

function FriendsUI:HasVisibleModernSideTabs()
	if not self.sideTabs then
		return false
	end
	for _, tab in ipairs(self.sideTabs) do
		if tab and tab.IsVisible and tab:IsVisible() then
			return true
		end
	end
	return false
end

function FriendsUI:GetAuxiliaryWindowOffset(legacyOffset, side)
	-- Reserve the tab rail only on the side where it is displayed.
	-- The visible rail is authoritative here: during Blizzard's side-window
	-- callback the stored style can briefly lag behind the already applied layout.
	local hasModernRail = self:IsModernActive() or self:HasVisibleModernSideTabs()
	return hasModernRail and self:GetSideTabPosition() == (side or "right") and 68 or (legacyOffset or 5)
end

function FriendsUI:GetRaidInfoMoverRuntimeState(window)
	if window ~= _G.RaidInfoFrame then
		return nil
	end
	local enhanceQoL = _G.EnhanceQoL
	local mover = enhanceQoL and enhanceQoL.Mover
	local variables = mover and mover.variables
	local runtimeState = variables and variables.runtimeState
	return runtimeState and runtimeState[window] or nil
end

function FriendsUI:AnchorAuxiliaryWindow(window, topOffset, screenAware)
	if not (window and BetterFriendsFrame) or window.BFL_DockDisabled then
		return false
	end
	if screenAware ~= false and BFL.WindowGeometry then
		window.BFL_DockTopOffset = topOffset or 0
		self.auxiliaryWindows = self.auxiliaryWindows or setmetatable({}, { __mode = "k" })
		self.auxiliaryWindows[window] = true
		if not window.BFL_ScreenDockHooked then
			window.BFL_ScreenDockHooked = true
			window:HookScript("OnShow", function()
				self:AnchorAuxiliaryWindow(window, window.BFL_DockTopOffset, true)
			end)
			window:HookScript("OnUpdate", function()
				if window.BFL_DockDisabled or window.BFL_Resizing then return end
				if InCombatLockdown() and window:IsProtected() then
					window.BFL_DockGeometry = nil
					return
				end
				local geometry = BFL.WindowGeometry
				local x, y, w, h = geometry:GetRect(BetterFriendsFrame)
				local scale = window:GetEffectiveScale()
				local windowWidth, windowHeight = window:GetSize()
				local rightGap, leftGap = self:GetAuxiliaryWindowOffset(nil, "right"), self:GetAuxiliaryWindowOffset(nil, "left")
				local preferredSide = self:GetSideTabPosition()
				local screenWidth, screenHeight = UIParent:GetSize()
				local uiScale = UIParent:GetEffectiveScale()
				local state = window.BFL_DockGeometry
				if not state or state[1] ~= x or state[2] ~= y or state[3] ~= w or state[4] ~= h
					or state[5] ~= scale or state[6] ~= windowWidth or state[7] ~= windowHeight
					or state[8] ~= rightGap or state[9] ~= leftGap or state[10] ~= preferredSide
					or state[11] ~= screenWidth or state[12] ~= screenHeight or state[13] ~= uiScale then
					window.BFL_DockGeometry = { x, y, w, h, scale, windowWidth, windowHeight, rightGap, leftGap,
						preferredSide, screenWidth, screenHeight, uiScale }
					self:AnchorAuxiliaryWindow(window, window.BFL_DockTopOffset, true)
				end
			end)
		end
		if InCombatLockdown() and window:IsProtected() then
			window.BFL_DockGeometry = nil
			return false
		end
		local ratio = BFL.WindowGeometry:GetRatio(BetterFriendsFrame)
		local moverState = self:GetRaidInfoMoverRuntimeState(window)
		local moverWasApplying = moverState and moverState.isApplying
		if moverState then moverState.isApplying = true end
		local rightGap = self:GetAuxiliaryWindowOffset(nil, "right") * ratio
		local leftGap = self:GetAuxiliaryWindowOffset(nil, "left") * ratio
		local preferredSide = self:GetSideTabPosition()
		local frameSettings = window == _G.BetterFriendlistSettingsFrame and BFL:GetModule("FrameSettings")
		local anchored, side
		if frameSettings and frameSettings.db then
			anchored, side = frameSettings:DockSettingsWindow(window, BetterFriendsFrame, rightGap,
				(topOffset or 0) * ratio, leftGap, preferredSide)
		else
			anchored, side = BFL.WindowGeometry:Dock(window, BetterFriendsFrame, rightGap,
				(topOffset or 0) * ratio, leftGap, preferredSide)
		end
		if moverState then moverState.isApplying = moverWasApplying end
		window.BFL_DockSide = side
		return anchored
	end
	-- EnhanceQoLMover restores saved UIParent coordinates from a SetPoint hook.
	-- While BFL owns RaidInfoFrame as a docked child, suppress only that runtime
	-- re-entry guard; do not alter the user's saved mover position or setting.
	local moverState = self:GetRaidInfoMoverRuntimeState(window)
	local moverWasApplying = moverState and moverState.isApplying
	if moverState then
		moverState.isApplying = true
	end
	window:ClearAllPoints()
	window:SetPoint(
		"TOPLEFT",
		BetterFriendsFrame,
		"TOPRIGHT",
		self:GetAuxiliaryWindowOffset(),
		topOffset or 0
	)
	if moverState then
		moverState.isApplying = moverWasApplying
	end
	return true
end

function FriendsUI:RefreshAuxiliaryWindowAnchors()
	for window in pairs(self.auxiliaryWindows or {}) do
		if window:IsShown() then self:AnchorAuxiliaryWindow(window, window.BFL_DockTopOffset, true) end
	end
	local hints = BFL:GetModule("FeatureHints")
	if hints and hints.IsShown and hints:IsShown() then hints:RefreshAppearance() end
end

function FriendsUI:RefreshRaidInfoFrameAnchor(frame)
	frame = frame or _G.RaidInfoFrame
	if not (frame and BetterFriendsFrame and frame.GetParent and frame:GetParent() == BetterFriendsFrame) then
		return false
	end
	return self:AnchorAuxiliaryWindow(frame, 0)
end

function FriendsUI:QueueRaidInfoFrameAnchorRefresh(frame)
	if not (frame and C_Timer and C_Timer.After) then
		return false
	end
	local function RefreshAnchor()
		if not frame:IsVisible() then
			return
		end
		self:RefreshRaidInfoFrameAnchor(frame)
	end
	-- Blizzard's Raid Info contents and side-window controller both perform
	-- deferred layout work. Reassert the dock after those passes have completed.
	C_Timer.After(0, RefreshAnchor)
	C_Timer.After(0.1, RefreshAnchor)
	return true
end

function FriendsUI:ShowAndAnchorRaidInfoFrame(frame)
	if not (frame and frame.Show) then
		return false
	end
	-- RaidInfoFrame carries Blizzard's own parent-relative anchor. Finalize BFL's
	-- docking only after OnShow has had a chance to restore that native point.
	frame:Show()
	local anchored = self:RefreshRaidInfoFrameAnchor(frame)
	if anchored then
		self:QueueRaidInfoFrameAnchorRefresh(frame)
	end
	return anchored
end

function FriendsUI:GetBroadcastFrame()
	local header = BetterFriendsFrame and BetterFriendsFrame.FriendsTabHeader
	local battleNetFrame = header and header.BattlenetFrame
	return battleNetFrame and battleNetFrame.BroadcastFrame
end

function FriendsUI:RefreshBroadcastFrameAnchor()
	local broadcastFrame = self:GetBroadcastFrame()
	if not broadcastFrame then
		return false
	end

	if self:IsModernActive() then
		return self:AnchorAuxiliaryWindow(broadcastFrame, 0)
	end

	local legacyState = self.legacyState
		and self.legacyState.frames
		and self.legacyState.frames["bnet.BroadcastFrame"]
	if legacyState then
		RestoreFrameState(legacyState, false)
		return true
	end
	return false
end

function FriendsUI:InstallBroadcastFrameAnchorHook()
	local broadcastFrame = self:GetBroadcastFrame()
	if not (broadcastFrame and broadcastFrame.HookScript) then
		return false
	end
	if not broadcastFrame.BFL_ModernAnchorHooked then
		broadcastFrame.BFL_ModernAnchorHooked = true
		broadcastFrame:HookScript("OnShow", function()
			self:RefreshBroadcastFrameAnchor()
		end)
	end
	return self:RefreshBroadcastFrameAnchor()
end

-- Blizzard owns this dialog and may show it before the BetterFriendlist window is loaded.
function FriendsUI:ApplyFriendsFriendsFrameTheme(frame)
	frame = frame or _G.FriendsFriendsFrame
	if not frame then
		return false
	end
	local theme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or self.currentTheme or "blizzard"
	if theme == "dark" or theme == "custom" or theme == "atrocity" or theme == "msuf" then
		local engine = BFL:GetModule("SkinEngine")
		local DarkTheme = BFL:GetModule("DarkTheme")
		if engine and engine.IsActive and engine:IsActive() and DarkTheme and DarkTheme.SkinCreatedFrame then
			DarkTheme:SkinCreatedFrame(frame)
			return true
		end
	elseif theme == "elvui" then
		local ElvUISkin = BFL:GetModule("ElvUISkin")
		return ElvUISkin and ElvUISkin.SkinFriendsFriendsFrame and ElvUISkin:SkinFriendsFriendsFrame(frame) == true
	elseif theme == "ellesmereui" then
		local EllesmereUISkin = BFL:GetModule("EllesmereUISkin")
		return EllesmereUISkin
			and EllesmereUISkin.SkinFriendsFriendsFrame
			and EllesmereUISkin:SkinFriendsFriendsFrame(frame) == true
	end
	return theme == "blizzard"
end

function FriendsUI:RefreshFriendsFriendsFrame()
	local frame = _G.FriendsFriendsFrame
	if not frame then
		return false
	end
	self:AnchorAuxiliaryWindow(frame, 0)
	self:ApplyFriendsFriendsFrameTheme(frame)
	return true
end

function FriendsUI:InstallFriendsFriendsFrameHook()
	local frame = _G.FriendsFriendsFrame
	if frame and frame.HookScript and not frame.BFL_FriendsFriendsOnShowHooked then
		frame.BFL_FriendsFriendsOnShowHooked = true
		frame:HookScript("OnShow", function()
			self:RefreshFriendsFriendsFrame()
		end)
	end
	if type(_G.FriendsFriendsFrame_Show) == "function" and hooksecurefunc and not self.friendsFriendsShowHookInstalled then
		hooksecurefunc("FriendsFriendsFrame_Show", function()
			self:RefreshFriendsFriendsFrame()
		end)
		self.friendsFriendsShowHookInstalled = true
	end
	return self:RefreshFriendsFriendsFrame()
end

function FriendsUI:RefreshRequests(newInvite)
	if not BetterFriendsFrame or not BetterFriendsFrame:IsShown() then
		self.requestsRefreshDirty = true
		self.pendingRequestsRefreshNewInvite = self.pendingRequestsRefreshNewInvite or newInvite == true
		return false
	end
	self.requestsRefreshDirty = nil
	local count = GetFriendInviteCount()
	local showRequests = self.selectedSection == "friend_requests" and self:IsModernActive()
	if showRequests then
		self:InitializeRequestsScrollBox()
	end
	if showRequests and self.requestsInitialized then
		local dataProvider = CreateDataProvider()
		local hasRealID = false
		local headerFormat = SOCIAL_UI_FRIEND_REQUESTS_RECEIVED_HEADER or "Friend Requests Received (%d)"
		dataProvider:Insert({ headerText = string.format(headerFormat, count) })
		dataProvider:Insert({ isSpacer = true })
		for index = 1, count do
			local info = self:NormalizeInvite(index)
			if info then
				dataProvider:Insert(info)
				hasRealID = hasRealID or self:IsRealIDInvite(info.friendLevel)
			end
		end
		self.root.RequestsFrame.ScrollBox:SetDataProvider(dataProvider, ScrollBoxConstants.RetainScrollPosition)
		self.root.RequestsFrame.EmptyLabel:SetShown(count == 0)
		local warningSeen = GetCVarBool and GetCVarBool("pendingInviteInfoShown")
		local realIDEnabled = false
		if BNGetInfo then
			local ok, _, _, _, _, _, _, enabled = pcall(BNGetInfo)
			realIDEnabled = ok and enabled == true
		end
		self.root.RequestsFrame.RealIDWarning:SetShown(hasRealID and realIDEnabled and not warningSeen)
		self:LayoutRequestsFrame()
	end
	if count == 0 then
		self:StopRequestGlow()
	elseif self:ShouldStartRequestGlow(newInvite) then
		self:StartRequestGlow()
	end
	self:RefreshNavigation()
end

function FriendsUI:ScheduleRequestsRefresh(newInvite)
	-- BN_FRIEND_INVITE_* events are synchronous. In particular,
	-- BNAcceptFriendInvite can remove and recycle the request card before its
	-- OnClick responder has returned. Coalesce the event and API fallback onto
	-- the next frame so the ScrollBox provider is replaced only once and never
	-- from inside the responder that owns the clicked button.
	self.pendingRequestsRefreshNewInvite = self.pendingRequestsRefreshNewInvite or newInvite == true
	if not BetterFriendsFrame or not BetterFriendsFrame:IsShown() then
		self.requestsRefreshDirty = true
		return
	end
	if self.pendingRequestsRefresh then
		return
	end

	self.pendingRequestsRefresh = true
	C_Timer.After(0, function()
		self.pendingRequestsRefresh = nil
		local showNewInvite = self.pendingRequestsRefreshNewInvite == true
		self.pendingRequestsRefreshNewInvite = nil
		self:RefreshRequests(showNewInvite)
	end)
end

function FriendsUI:RestoreLegacyTabs(resetSelection)
	local frame = BetterFriendsFrame
	if not (frame and BFL.IsRetail) then
		return
	end

	-- The navigation IDs also route Modern sections. Register the native text
	-- tabs only after their widgets exist.
	if not frame.BottomTab1 and self.EnsureLegacyNavigation then self:EnsureLegacyNavigation(frame) end
	frame.Tabs = {
		frame.BottomTab1,
		frame.BottomTab2,
		frame.BottomTab3,
		frame.BottomTab4,
	}
	PanelTemplates_SetNumTabs(frame, 4)
	for _, tab in ipairs(frame.Tabs) do
		if tab then
			tab:Show()
		end
	end
	local bottomSelection = resetSelection and 1 or (PanelTemplates_GetSelectedTab(frame) or frame.selectedTab or 1)
	if bottomSelection < 1 or bottomSelection > 4 then
		bottomSelection = 1
	end
	PanelTemplates_SetTab(frame, bottomSelection)
	PanelTemplates_UpdateTabs(frame)

	local header = frame.FriendsTabHeader
	if not header then
		return
	end
	local capabilities = self:GetCapabilities()
	local visibleTopTabs = {
		[1] = true,
		[2] = capabilities.recent_allies == true,
		[3] = capabilities.recruit_a_friend == true,
		[4] = capabilities.guild == true,
	}
	header.Tabs = { header.Tab1, header.Tab2, header.Tab3, header.Tab4 }
	PanelTemplates_SetNumTabs(header, 4)

	local previousVisibleTab
	for index = 1, 4 do
		local tab = header["Tab" .. index]
		if tab then
			tab:ClearAllPoints()
			if index == 1 then
				tab:SetPoint("TOPLEFT", header, "TOPLEFT", 18, -95)
			elseif previousVisibleTab then
				tab:SetPoint("TOPLEFT", previousVisibleTab, "TOPRIGHT", 3, 0)
			end
			tab:SetShown(visibleTopTabs[index] == true)
			if visibleTopTabs[index] then
				previousVisibleTab = tab
			end
		end
	end

	local topSelection = resetSelection and 1 or (PanelTemplates_GetSelectedTab(header) or header.selectedTab or 1)
	if not visibleTopTabs[topSelection] then
		topSelection = 1
	end
	PanelTemplates_SetTab(header, topSelection)
	PanelTemplates_UpdateTabs(header)
	-- Some PanelTemplates variants show every registered tab during their update.
	-- Reapply the capability mask and compact chain after the visual refresh.
	previousVisibleTab = nil
	for index = 1, 4 do
		local tab = header["Tab" .. index]
		if tab then
			tab:ClearAllPoints()
			if index == 1 then
				tab:SetPoint("TOPLEFT", header, "TOPLEFT", 18, -95)
			elseif previousVisibleTab then
				tab:SetPoint("TOPLEFT", previousVisibleTab, "TOPRIGHT", 3, 0)
			end
			tab:SetShown(visibleTopTabs[index] == true)
			if visibleTopTabs[index] then
				previousVisibleTab = tab
			end
		end
	end
	if BFL.ApplyTabFonts then
		-- PanelTemplates_UpdateTabs may have resized the tabs even when the font
		-- signature is unchanged. Force the Legacy compact-chain pass to run.
		if BFL._tabFontCache then
			BFL._tabFontCache.signature = nil
		end
		BFL:ApplyTabFonts()
	end
	self:UpdateLegacyRecruitmentButtonVisibility()
end

-- BetterFriendlist.xml v2.7.0 places the shared Legacy content inset directly
-- below the first top tab. Modern mode temporarily repurposes this region, so
-- restore the XML contract verbatim when returning to Legacy. Anchoring the
-- inset to the main frame instead moves every Legacy search, tab, and list.
function FriendsUI:ApplyModernPortrait(frame, root, sampleSimpleMode)
	frame = frame or BetterFriendsFrame
	root = root or self.root
	if not frame then
		return
	end
	local db = GetDB()
	local simpleMode = sampleSimpleMode
	if simpleMode == nil then simpleMode = db and db.simpleMode == true end
	local palette, themed = self:GetModernThemeColors()
	local flatTheme = BFL.UsesFlatTheme and BFL:UsesFlatTheme() == true
	local hideThemeAvatar = BFL.IsThemeAvatarHidden and BFL:IsThemeAvatarHidden()
	local showNativePortraitChrome = not simpleMode and not flatTheme and not hideThemeAvatar
	frame._bflModernPortraitChromeShown = showNativePortraitChrome
	-- PortraitFrame can restore its native portrait and corner artwork whenever
	-- the panel is shown. Reapply this state on every Modern layout pass rather
	-- than caching only the setting transition.
	if frame.SetPortraitShown then
		frame:SetPortraitShown(showNativePortraitChrome)
	end

	-- ButtonFrameTemplate_HidePortrait also moves Bg, Inset and
	-- TitleContainer. Modern owns the Contacts control-row compaction
	-- separately, so keep the frame geometry untouched here and exchange the
	-- integrated portrait corner artwork directly.
	local topLeftCorner = frame.NineSlice and frame.NineSlice.TopLeftCorner
	if topLeftCorner and topLeftCorner.SetAtlas then
		pcall(
			topLeftCorner.SetAtlas,
			topLeftCorner,
			showNativePortraitChrome and "UI-Frame-PortraitMetal-CornerTopLeft" or "UI-Frame-Metal-CornerTopLeft",
			true
		)
	end

	-- The native portrait TitleContainer is intentionally asymmetric. Anchor
	-- only its text to the actual frame so the title remains centered at every
	-- width and in both Simple Mode states without moving Battle.net chrome.
	local titleText = (frame.TitleContainer and frame.TitleContainer.TitleText) or frame.TitleText
	if titleText then
		titleText:ClearAllPoints()
		titleText:SetPoint("TOPLEFT", frame, "TOPLEFT", 72, -5)
		titleText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -72, -5)
		titleText:SetJustifyH("CENTER")
	end

	-- Parent-layer portrait regions render below child frames and would be cut
	-- by the Battle.net bar. Modern therefore owns a child-frame portrait layer.
	SafeShow(frame.portrait, false)
	SafeShow(frame.PortraitIcon, false)
	SafeShow(frame.PortraitMask, false)
	-- The Modern overlay supplies the portrait artwork.
	SafeShow(frame.PortraitButton, false)
	-- External flat skins own a compact BFL logo and must not inherit the
	-- high-level PortraitFrame container restored by Blizzard's OnShow path.
	if frame.PortraitContainer then
		SafeShow(frame.PortraitContainer, showNativePortraitChrome)
		if frame.PortraitContainer.SetAlpha then
			frame.PortraitContainer:SetAlpha(showNativePortraitChrome and 1 or 0)
		end
	end
	local portrait = root and root.PortraitOverlay
	if portrait then
		portrait:ClearAllPoints()
		if themed then
			-- Flat themes use the established compact square; EUI supplies a lower
			-- offset so the BFL mark sits inside its Battle.net header strip.
			local portraitOffsetX = tonumber(palette and palette.portraitOffsetX)
				or MODERN_THEMED_PORTRAIT_OFFSET_X
			local portraitOffsetY = tonumber(palette and palette.portraitOffsetY)
				or MODERN_THEMED_PORTRAIT_OFFSET_Y
			local portraitSize = tonumber(palette and palette.portraitSize) or MODERN_THEMED_PORTRAIT_SIZE
			portrait:SetPoint(
				"TOPLEFT",
				frame,
				"TOPLEFT",
				portraitOffsetX,
				portraitOffsetY
			)
			portrait:SetSize(portraitSize, portraitSize)
			if portrait.Icon then
				portrait.Icon:SetSize(portraitSize, portraitSize)
				if portrait.Mask and portrait.Icon.RemoveMaskTexture and not portrait.BFL_ModernSquarePortrait then
					portrait.Icon:RemoveMaskTexture(portrait.Mask)
				end
			end
			SafeShow(portrait.Mask, false)
			portrait.BFL_ModernSquarePortrait = true
		else
			portrait:SetPoint("TOPLEFT", root, "TOPLEFT", -5, 7)
			portrait:SetSize(MODERN_PORTRAIT_SIZE, MODERN_PORTRAIT_SIZE)
			if portrait.Icon then
				portrait.Icon:SetSize(MODERN_PORTRAIT_SIZE, MODERN_PORTRAIT_SIZE)
				if portrait.Mask and portrait.Icon.AddMaskTexture and portrait.BFL_ModernSquarePortrait then
					portrait.Icon:AddMaskTexture(portrait.Mask)
				end
			end
			if portrait.Mask then
				portrait.Mask:SetSize(MODERN_PORTRAIT_SIZE, MODERN_PORTRAIT_SIZE)
			end
			SafeShow(portrait.Mask, true)
			portrait.BFL_ModernSquarePortrait = nil
		end
		SafeShow(portrait, not simpleMode and not hideThemeAvatar)
	end
	-- PortraitFrame restores NineSlice artwork whenever it updates portrait
	-- visibility. Reassert the flat Modern theme shell after that native pass.
	if BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme() then
		local SkinEngine = BFL:GetModule("SkinEngine")
		if SkinEngine and SkinEngine.IsActive and SkinEngine:IsActive() then
			SkinEngine:StripButtonFrameArtwork(frame, 0)
		end
	end
end

-- Refresh the Modern configuration-dependent geometry without rebuilding the
-- complete interface style.  Settings callbacks use this contract when a
-- visibility-affecting option changes; the friend-list render hot path must
-- not be responsible for repairing unrelated frame geometry.

function FriendsUI:GetSelectedSection()
	if self.selectedSection then
		return self.selectedSection
	end
	if BetterFriendsFrame then
		local bottom = PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(BetterFriendsFrame) or 1
		local header = BetterFriendsFrame.FriendsTabHeader
		local top = header and PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(header) or 1
		return self:GetSectionForLegacyTabs(bottom, top)
	end
	return "friends"
end

function FriendsUI:EndTemporaryRequests()
	if self.temporaryRequests then
		self.temporaryRequests = nil
		if self.selectedSection == "friend_requests" then self.selectedSection = nil end
		self.navigationDirty = true
	end
end

function FriendsUI:AddRequestShortcut(menu)
	if not self:IsModernActive() or not self:GetCapabilities().friend_requests then return end
	local count = self:GetSectionCount("friend_requests")
	if count > 0 then
		menu:CreateButton(string.format("%s (%d)", GetL().FRIENDS_UI_SECTION_REQUESTS, count), function()
			if self:GetCapabilities().friend_requests then self:SelectSection("friend_requests") end
		end)
	end
end

function FriendsUI:SelectSection(sectionID)
	-- An explicit request can temporarily reveal a hidden tab, never an unsupported one.
	if sectionID ~= "friend_requests" or not self:IsModernActive() then
		self.temporaryRequests = nil
	elseif not self:IsSectionAvailable(sectionID) and self:GetCapabilities().friend_requests then
		self.temporaryRequests = true
	end
	if not SECTION_BY_ID[sectionID] then
		sectionID = "friends"
	end
	if not self:IsSectionAvailable(sectionID) or (sectionID == "raid" and self:IsStoryRaidTabRestricted()) then
		sectionID = self:BuildAvailableSectionIDs()[1] or "friends"
	end
	if not self:IsModernActive() and sectionID == "friend_requests" then
		sectionID = "friends"
	end
	local gamepad = BFL:GetModule("ForeverGamepad")
	if gamepad and sectionID ~= self.selectedSection then
		gamepad:CloseOwnedMenu(BetterFriendsFrame)
	end
	self.selectedSection = sectionID
	self.selectingSection = true
	if self:IsModernActive() and sectionID == "friend_requests" then
		self:HideAllContentFrames()
		self:StopRequestGlow()
		self:RefreshRequests(false)
	else
		local definition = SECTION_BY_ID[sectionID]
		if definition and definition.bottomTab and BetterFriendsFrame_ShowBottomTab then
			BetterFriendsFrame_ShowBottomTab(definition.bottomTab)
		end
		if definition and definition.topTab and BetterFriendsFrame_ShowTab then
			BetterFriendsFrame_ShowTab(definition.topTab)
		end
	end
	if self:IsModernActive() then
		self:ApplyModernContentLayout(sectionID)
	end
	self.selectingSection = false
	if gamepad then gamepad:RequestRefresh(true) end
	return sectionID
end

local function OpenSectionInWindow(self, sectionID)
	BFL:ShowBetterFriendsWindow()
	return self:SelectSection(sectionID) == "friends"
end

local function OpenSection(self, sectionID)
	local definition = SECTION_BY_ID[sectionID]
	return BFL:WithFriendsOpenDisplay(OpenSectionInWindow, definition and definition.contentFrame, self, sectionID)
end

function FriendsUI:ToggleSection(sectionID)
	if not self:IsSectionAvailable(sectionID) and not (sectionID == "friend_requests" and self:GetCapabilities().friend_requests) then
		return false
	end
	if BetterFriendsFrame and BetterFriendsFrame:IsShown() and self:GetSelectedSection() == sectionID then
		HideBetterFriendsFrame()
		return
	end
	OpenSection(self, sectionID)
end

function FriendsUI:OnTextScaleUpdated()
	if not BetterFriendsFrame or not BetterFriendsFrame:IsShown() then
		self.textScaleDirty = true
		return
	end
	self.textScaleDirty = nil
	local FriendsList = BFL:GetModule("FriendsList")
	if FriendsList and FriendsList.OnTextScaleUpdated then
		FriendsList:OnTextScaleUpdated()
	end
	local RecentAllies = BFL:GetModule("RecentAllies")
	if RecentAllies and RecentAllies.OnTextScaleUpdated then
		RecentAllies:OnTextScaleUpdated()
	end
	local RAF = BFL:GetModule("RAF")
	if RAF and RAF.OnTextScaleUpdated then
		RAF:OnTextScaleUpdated()
	end
	if self.requestsInitialized then
		self:RefreshRequests(false)
		self:LayoutRealIDWarning()
	end
	if self:IsModernActive() then
		self:ApplyModernContentLayout(self:GetSelectedSection() or "friends", true)
	end
	self:RefreshFriendsFriendsFrame()
end

function FriendsUI:HideOwnedSideWindows()
	local broadcastFrame = self:GetBroadcastFrame()
	if broadcastFrame and broadcastFrame:IsShown() then
		if broadcastFrame.HideFrame then
			broadcastFrame:HideFrame()
		else
			broadcastFrame:Hide()
		end
	end

	local ignoreWindow = BetterFriendsFrame and BetterFriendsFrame.IgnoreListWindow
	if ignoreWindow and ignoreWindow:IsShown() then
		ignoreWindow:Hide()
	end

	if RaidInfoFrame and RaidInfoFrame:IsShown() and RaidInfoFrame:GetParent() == BetterFriendsFrame then
		RaidInfoFrame:Hide()
	end

	self.activeSocialSideWindowType = nil
end

function FriendsUI:HideSocialUIReplacement()
	self:HideOwnedSideWindows()
	if BetterFriendsFrame and BetterFriendsFrame:IsShown() then
		if HideBetterFriendsFrame then
			HideBetterFriendsFrame()
		else
			BetterFriendsFrame:Hide()
		end
	end
end

function FriendsUI:OpenSocialUISection(sectionID)
	sectionID = self:GetSectionForSocialTab(sectionID) or sectionID or "friends"
	return OpenSection(self, sectionID)
end

function FriendsUI:ToggleSocialUIReplacement()
	if BetterFriendsFrame and BetterFriendsFrame:IsShown() then
		self:HideSocialUIReplacement()
	else
		self:HideOwnedSideWindows()
		self:OpenSocialUISection(self:GetSelectedSection() or "friends")
	end
end

function FriendsUI:ShowSocialSideWindow(sideWindowType)
	local sideTypes = _G.SocialUISideWindowType
	if not sideTypes then
		return false
	end

	self:HideOwnedSideWindows()
	local opened = false
	local function TrackWindow(window)
		if not (window and window.HookScript) then
			return
		end
		window.BFL_SocialSideWindowType = sideWindowType
		if not window.BFL_SocialSideWindowHideHooked then
			window.BFL_SocialSideWindowHideHooked = true
			window:HookScript("OnHide", function(hiddenWindow)
				if self.activeSocialSideWindowType == hiddenWindow.BFL_SocialSideWindowType then
					self.activeSocialSideWindowType = nil
				end
			end)
		end
	end
	if sideWindowType == sideTypes.BattleNetBroadcastFrame then
		local broadcastFrame = BFL:EnsureBroadcastFrame()
		if broadcastFrame then
			self:AnchorAuxiliaryWindow(broadcastFrame, 0)
			if broadcastFrame.ShowFrame then
				broadcastFrame:ShowFrame()
			else
				broadcastFrame:Show()
			end
			TrackWindow(broadcastFrame)
			opened = true
		end
	elseif sideWindowType == sideTypes.IgnoreListFrame then
		local ignoreWindow = BetterFriendsFrame and BetterFriendsFrame.IgnoreListWindow
		if ignoreWindow then
			self:AnchorAuxiliaryWindow(ignoreWindow, 0)
			ignoreWindow:Show()
			TrackWindow(ignoreWindow)
			opened = true
		end
	elseif sideWindowType == sideTypes.RaidInfoFrame then
		if not RaidInfoFrame and C_AddOns and C_AddOns.LoadAddOn then
			pcall(C_AddOns.LoadAddOn, "Blizzard_RaidUI")
		end
		if BetterFriendsFrame and BetterRaidFrame_RaidInfoButton_OnClick then
			BetterRaidFrame_RaidInfoButton_OnClick()
			opened = RaidInfoFrame and RaidInfoFrame:IsShown() or false
			if opened then
				TrackWindow(RaidInfoFrame)
			end
		end
	elseif sideWindowType == sideTypes.BattleNetUnavailableNoticeFrame then
		-- BFL exposes the same state inline in the Battle.net header. Keeping the
		-- main frame open is the BFL equivalent of Blizzard's separate notice.
		opened = true
	end

	if opened then
		self.activeSocialSideWindowType = sideWindowType
	end
	return opened
end

function FriendsUI:ToggleSocialSectionAndSideWindow(tabType, sideWindowType)
	local sectionID = self:GetSectionForSocialTab(tabType) or "friends"
	local alreadyOpen = BetterFriendsFrame
		and BetterFriendsFrame:IsShown()
		and self:GetSelectedSection() == sectionID
		and self.activeSocialSideWindowType == sideWindowType
	if alreadyOpen then
		self:HideSocialUIReplacement()
		return
	end

	self:OpenSocialUISection(sectionID)
	self:ShowSocialSideWindow(sideWindowType)
end

function FriendsUI:SetStyle(style)
	if not IsModernStyle(style) and style ~= STYLE_LEGACY then
		return false
	end
	if style == STYLE_TABLE and not self:IsTableStyleSelectable() then return false end
	if IsModernStyle(style) and not self:IsModernStyleSelectable() and not self:IsModernForceEnabled() then
		return false
	end
	if style == STYLE_TABLE and not BFL:LoadTableView(true) then return false end
	local FrameSettings = BFL:GetModule("FrameSettings")
	if FrameSettings and FrameSettings.SavePosition then
		FrameSettings:SavePosition()
	end
	local DB = BFL:GetModule("DB")
	if DB then
		DB:Set("friendsFrameStyle", style)
	elseif BetterFriendlistDB then
		BetterFriendlistDB.friendsFrameStyle = style
	end
	self:ApplyEffectiveStyle("setting")
	return true
end

function FriendsUI:SetModernForceEnabled(enabled)
	if not BFL.IsRetail then
		return false
	end
	enabled = enabled == true
	local DB = BFL:GetModule("DB")
	if DB then
		DB:Set("forceModernFriendsUI", enabled)
		if enabled then
			DB:Set("friendsFrameStyle", STYLE_MODERN)
		end
	elseif BetterFriendlistDB then
		BetterFriendlistDB.forceModernFriendsUI = enabled
		if enabled then
			BetterFriendlistDB.friendsFrameStyle = STYLE_MODERN
		end
	end
	self:ApplyEffectiveStyle("force-modern")
	local Settings = BFL:GetModule("Settings")
	if Settings and Settings.RefreshGeneralTab then
		Settings:RefreshGeneralTab()
	end
	local AppearanceOnboarding = BFL:GetModule("AppearanceOnboarding")
	if AppearanceOnboarding and AppearanceOnboarding.OnModernAvailabilityChanged then
		AppearanceOnboarding:OnModernAvailabilityChanged("force-modern")
	end
	return true
end

function FriendsUI:RefreshEffectiveStyleOnShow()
	local effective = self:GetEffectiveStyle()
	if self.pendingStyle or self.appliedStyle ~= effective then
		return self:ApplyEffectiveStyle("show-style-change")
	end

	-- The frame hierarchy and selected section survive Hide/Show. Reapplying the
	-- complete style here needlessly rebuilds controls, refreshes the friend
	-- provider, and asks every theme integration to reskin all of its windows.
	-- Refresh only the visual state which Blizzard's frame templates can restore.
	if IsModernStyle(effective) then
		-- Blizzard can restore child visibility, anchors, and template artwork
		-- while the frame is hidden.  Reassert only the selected section's
		-- configuration-dependent layout instead of rebuilding the entire style.
		self:RefreshModernConfigurationLayout("frame-show")
		-- ElvUI does not use BFL's flat-theme palette and therefore owns its own
		-- portrait suppression. EUI schedules its focused facade pass from the
		-- frame's OnShow hook; Dark and Custom need no work beyond the portrait.
		local theme = (BFL.GetEffectiveTheme and BFL:GetEffectiveTheme()) or self.currentTheme
		if theme == "elvui" then
			local ElvUISkin = BFL:GetModule("ElvUISkin")
			if ElvUISkin and ElvUISkin.RefreshModernSkin then
				ElvUISkin:RefreshModernSkin()
			end
		elseif theme == "ellesmereui" then
			local EllesmereUISkin = BFL:GetModule("EllesmereUISkin")
			if EllesmereUISkin and EllesmereUISkin.RefreshModernPortraitCorner then
				EllesmereUISkin:RefreshModernPortraitCorner(BetterFriendsFrame)
			end
		end
	else
		self:RestoreLegacyTabs(false)
		local EllesmereUISkin = BFL:GetModule("EllesmereUISkin")
		if EllesmereUISkin and EllesmereUISkin.RefreshMainFrame then
			EllesmereUISkin:RefreshMainFrame("friends-ui-show")
		end
		self:RestoreLegacyHeaderActions()
		self:QueueLegacyHeaderActionRestore()
	end
	return true
end

-- Detached Settings also updates this preference before the main window exists.
function FriendsUI:RefreshModernConfigurationLayout(reason)
	if not (self:IsModernActive() and self.root and BetterFriendsFrame) then
		return false
	end
	if not BetterFriendsFrame:IsShown() then
		self.modernConfigurationDirty = true
		self.lastModernConfigurationLayoutReason = reason
		return false
	end

	self.modernConfigurationDirty = nil
	self:ApplyModernPortrait()
	self:ApplyModernContentLayout(self:GetSelectedSection() or "friends", true)
	self:RefreshModernSideTabSelection()
	self.lastModernConfigurationLayoutReason = reason
	return true
end

function FriendsUI:ApplyEffectiveStyle(reason)
	if not BetterFriendsFrame then return false end
	local effective = self:GetEffectiveStyle()
	if InCombatLockdown and InCombatLockdown() then
		self.pendingStyle = effective
		-- A window first created in combat still has the template's fixed-size
		-- scroll frame. Anchor only the new, unprotected Friends view now.
		-- Keep tab changes, theme integrations and the full pass deferred.
		if reason == "show-style-change" and not self.appliedStyle and IsModernStyle(effective)
			and not BetterFriendsFrame:IsProtected() and self:GetSelectedSection() == "friends"
			and (effective ~= STYLE_TABLE or BFL:GetModule("TableView"))
		then
			self.appliedStyle = effective
			self.selectedSection = "friends"
			self:ApplyModernLayout()
			-- The fixed-width fades otherwise show through the Table until the
			-- theme pass. Only update the addon's own background textures here.
			self:ApplyModernContactSurfaceTheme(self.root, self:GetModernThemeColors())
			self:ApplyModernContentLayout("friends")
		end
		return false
	end
	if effective == STYLE_TABLE and not BFL:LoadTableView() then
		effective = STYLE_MODERN
	end
	local tableView = BFL:GetModule("TableView")
	if tableView and (effective == STYLE_TABLE or self.appliedStyle == STYLE_TABLE) then
		tableView:BeginLayoutBatch()
	end
	local FriendsList = BFL:GetModule("FriendsList")
	if FriendsList and FriendsList.ScheduleStyleRefresh then
		FriendsList:ScheduleStyleRefresh()
	end
	local selected = self:GetSelectedSection()
	if self.appliedStyle and self.appliedStyle ~= effective then
		local gamepad = BFL:GetModule("ForeverGamepad")
		if gamepad then gamepad:CloseOwnedMenu(BetterFriendsFrame) end
		if BFL.NativeFriendsSearch then BFL.NativeFriendsSearch:ReleaseInput() end
		local previousFrameSettings = BFL:GetModule("FrameSettings")
		if previousFrameSettings and previousFrameSettings.SavePosition then
			if previousFrameSettings.StopMainWindowResize then previousFrameSettings:StopMainWindowResize(BetterFriendsFrame) end
			previousFrameSettings:SavePosition()
		end
	end
	self.appliedStyle = effective
	self.pendingStyle = nil
	if tableView then tableView:OnStyleChanged() end
	if IsModernStyle(effective) then
		self:ApplyModernLayout()
	else
		self:RestoreLegacyLayout()
	end
	-- RAF replaces action buttons according to the active style. Run it only
	-- after the frame hierarchy has been restored so Legacy can never mistake
	-- the Modern inset for the main frame owner.
	local RAF = BFL:GetModule("RAF")
	local rafFrame = BetterFriendsFrame and BetterFriendsFrame.RecruitAFriendFrame
	if RAF and RAF.ApplyFrameStyle and rafFrame then
		RAF:ApplyFrameStyle(rafFrame)
	end
	if RAF and RAF.AnchorRewardsFrame and RecruitAFriendRewardsFrame and RecruitAFriendRewardsFrame:IsShown() then
		RAF:AnchorRewardsFrame()
	end
	local FrameSettings = BFL:GetModule("FrameSettings")
	if FrameSettings and FrameSettings.ApplySettings then
		FrameSettings:ApplySettings()
	end
	local QuickJoin = BFL:GetModule("QuickJoin")
	if QuickJoin and QuickJoin.ApplyFriendsUIStyle then
		QuickJoin:ApplyFriendsUIStyle()
	end
	local ThemeManager = BFL:GetModule("ThemeManager")
	if ThemeManager and ThemeManager.ApplyCurrentTheme then
		self.applyingStyle = true
		ThemeManager:ApplyCurrentTheme()
		self.applyingStyle = nil
	end
	self:SelectSection(selected)
	self:RefreshRaidInfoFrameAnchor()
	local WhoFrame = BFL:GetModule("WhoFrame")
	if WhoFrame then
		if effective == STYLE_LEGACY then
			if WhoFrame.RestoreLegacyLayout then
				WhoFrame:RestoreLegacyLayout()
			end
		end
		if WhoFrame.RefreshActionButtonState then
			WhoFrame:RefreshActionButtonState()
		end
	end
	if effective == STYLE_LEGACY then
		self:RestoreLegacyTabs(false)
		if FriendsList and FriendsList.UpdateSearchBoxState then
			FriendsList:UpdateSearchBoxState()
		end
		if FriendsList and FriendsList.UpdateScrollBoxExtent then
			FriendsList:UpdateScrollBoxExtent()
		end
	end
	local Settings = BFL:GetModule("Settings")
	if Settings and Settings.RefreshVisibleWindowAnchor then
		Settings:RefreshVisibleWindowAnchor()
	end
	if BFL.FontManager then BFL.FontManager:RefreshWindowFonts() end
	if effective == STYLE_LEGACY then
		-- Theme and tab refreshes may run their own visibility pass. Legacy owns
		-- these title-bar controls, so assert their final state afterwards.
		self:RestoreLegacyHeaderActions()
		self:QueueLegacyHeaderActionRestore()
	end
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.UpdateAvailability and review.frame and review.frame:IsShown() then review:UpdateAvailability() end
	return true
end

function FriendsUI:OnLegacyTabSelected()
	if self.selectingSection then
		return
	end
	local bottom = PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(BetterFriendsFrame) or 1
	local header = BetterFriendsFrame and BetterFriendsFrame.FriendsTabHeader
	local top = header and PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(header) or 1
	self.temporaryRequests = nil
	self.selectedSection = self:GetSectionForLegacyTabs(bottom, top)
	if self:IsModernActive() then
		self:ApplyModernContentLayout(self.selectedSection)
	else
		-- Bottom-tab changes hide and show the header as a whole. Rebuild its
		-- capability mask afterwards so Guild does not disappear when returning
		-- to Contacts, and keep RAF's action button tied to the selected top tab.
		self:RestoreLegacyTabs(false)
	end
end

function FriendsUI:InstallTabHooks()
	if self.tabHooksInstalled or not hooksecurefunc then
		return
	end
	if BetterFriendsFrame_ShowTab then
		hooksecurefunc("BetterFriendsFrame_ShowTab", function()
			self:OnLegacyTabSelected()
		end)
	end
	if BetterFriendsFrame_ShowBottomTab then
		hooksecurefunc("BetterFriendsFrame_ShowBottomTab", function()
			self:OnLegacyTabSelected()
		end)
	end
	self.tabHooksInstalled = true
end

function FriendsUI:InstallSocialUIRedirects()
	if self.redirectsInstalled and self.socialUIRedirectControl == _G.SocialUIControl then
		return
	elseif self.redirectsInstalled then
		self:RestoreSocialUIRedirects()
	end
	if not (BFL.IsRetail and self:IsSocialUIAvailable()) then
		return
	end
	if not _G.SocialUIControl then
		return
	end
	self.redirectsInstalled = true
	self.originalToggleSocialUI = _G.ToggleSocialUI
	self.originalSocialUIControl = {}
	if SocialUIControl then
		for _, key in ipairs({ "Toggle", "OpenToTab", "ToggleToTab", "ToggleToTabAndSideWindow", "Hide" }) do
			self.originalSocialUIControl[key] = SocialUIControl[key]
		end
	end
	self.socialUIRedirectControl = SocialUIControl
	self.socialUIRedirectFunctions = {}
	self.socialUIRedirectFunctions.ToggleSocialUI = function()
		self:ToggleSocialUIReplacement()
	end
	_G.ToggleSocialUI = self.socialUIRedirectFunctions.ToggleSocialUI
	if SocialUIControl then
		self.socialUIRedirectFunctions.Toggle = function()
			self:ToggleSocialUIReplacement()
		end
		self.socialUIRedirectFunctions.OpenToTab = function(tabType)
			self:HideOwnedSideWindows()
			self:OpenSocialUISection(tabType)
		end
		self.socialUIRedirectFunctions.ToggleToTab = function(tabType)
			self:HideOwnedSideWindows()
			self:ToggleSection(self:GetSectionForSocialTab(tabType) or "friends")
		end
		self.socialUIRedirectFunctions.ToggleToTabAndSideWindow = function(tabType, sideWindowType)
			self:ToggleSocialSectionAndSideWindow(tabType, sideWindowType)
		end
		self.socialUIRedirectFunctions.Hide = function()
			self:HideSocialUIReplacement()
		end
		SocialUIControl.Toggle = self.socialUIRedirectFunctions.Toggle
		SocialUIControl.OpenToTab = self.socialUIRedirectFunctions.OpenToTab
		SocialUIControl.ToggleToTab = self.socialUIRedirectFunctions.ToggleToTab
		SocialUIControl.ToggleToTabAndSideWindow = self.socialUIRedirectFunctions.ToggleToTabAndSideWindow
		SocialUIControl.Hide = self.socialUIRedirectFunctions.Hide
	end
end

function FriendsUI:RestoreSocialUIRedirects()
	if not self.redirectsInstalled then
		return
	end
	local redirects = self.socialUIRedirectFunctions or {}
	if _G.ToggleSocialUI == redirects.ToggleSocialUI then
		_G.ToggleSocialUI = self.originalToggleSocialUI
	end
	local control = self.socialUIRedirectControl
	if control and self.originalSocialUIControl then
		for _, key in ipairs({ "Toggle", "OpenToTab", "ToggleToTab", "ToggleToTabAndSideWindow", "Hide" }) do
			if control[key] == redirects[key] then
				control[key] = self.originalSocialUIControl[key]
			end
		end
	end
	self.redirectsInstalled = false
	self.originalToggleSocialUI = nil
	self.originalSocialUIControl = nil
	self.socialUIRedirectControl = nil
	self.socialUIRedirectFunctions = nil
end

function FriendsUI:EnsureSocialUIRedirects()
	if not BFL.IsRetail then
		return
	end
	if not self:IsSocialUIAvailable() then
		self:RestoreSocialUIRedirects()
		return
	end
	if not _G.SocialUIControl and C_AddOns and C_AddOns.LoadAddOn then
		pcall(C_AddOns.LoadAddOn, "Blizzard_SocialUIShared")
	end
	self:InstallSocialUIRedirects()
end

function FriendsUI:GetBlizzardSocialTab(sectionID)
	local tab = _G.SocialUITabType
	if not tab then
		return nil
	end
	return self:GetSocialTabForSection(sectionID) or tab.Friends
end

function FriendsUI:OpenLoadedBlizzardSocialUI(frame, tabType)
	if not frame then
		return false
	end
	if frame:IsShown() then
		if tabType and frame.SelectTab then
			frame:SelectTab(tabType)
		end
		return true
	end
	if tabType and frame.SetDeferredOpenTab then
		frame:SetDeferredOpenTab(tabType)
	end
	local originalControl = self.originalSocialUIControl
	if originalControl and originalControl.Toggle then
		originalControl.Toggle()
		return true
	end
	if ShowUIPanel then
		ShowUIPanel(frame)
	elseif frame.Show then
		frame:Show()
	end
	return true
end

function FriendsUI:OpenBlizzardSocialUI(sectionID)
	if not _G.SocialUIFrame and C_AddOns and C_AddOns.LoadAddOn then
		pcall(C_AddOns.LoadAddOn, "Blizzard_SocialUI")
	end
	if BFL.NativeFriendsSearch then BFL.NativeFriendsSearch:Observe(_G.SocialUIFrame) end
	local tabType = self:GetBlizzardSocialTab(sectionID or self:GetSelectedSection())
	return self:OpenLoadedBlizzardSocialUI(_G.SocialUIFrame, tabType)
end

local function HasInitializedScrollBox(scrollBox)
	return scrollBox and scrollBox.ForEachFrame and scrollBox.GetView and scrollBox:GetView()
end

function FriendsUI:RefreshModernThemeRows()
	if not self:IsModernActive() then
		return
	end

	local FriendsList = BFL:GetModule("FriendsList")
	if FriendsList and HasInitializedScrollBox(FriendsList.scrollBox) then
		FriendsList.scrollBox:ForEachFrame(function(row)
			if row.CardBackground then
				self:StyleFriendCard(row)
			elseif row.HeaderText then
				self:StyleGroupHeader(row)
			end
		end)
	end

	local requests = self.root and self.root.RequestsFrame
	if requests and HasInitializedScrollBox(requests.ScrollBox) then
		requests.ScrollBox:ForEachFrame(function(row)
			if row.Background then
				self:StyleRequestCard(row)
			elseif row.ButtonText then
				self:StyleRequestHeader(row)
			end
		end)
	end

	local recent = BetterFriendsFrame and BetterFriendsFrame.RecentAlliesFrame
	if recent and HasInitializedScrollBox(recent.ScrollBox) then
		local palette, themed = self:GetModernThemeColors()
		local SkinEngine = BFL:GetModule("SkinEngine")
		recent.ScrollBox:ForEachFrame(function(row)
			if row.PartyButton then
				if row.CardBackground then self:StyleFriendCard(row) end
				row.PartyButton.BFL_DarkForceFlatButton = themed and not palette.preserveNativeInviteButtons and true or nil
				if themed and SkinEngine and SkinEngine.RefreshRow then
					SkinEngine:RefreshRow(row)
				end
			elseif row.Text and row.Background then
				local RecentAllies = BFL:GetModule("RecentAllies")
				if RecentAllies and RecentAllies.InitializeHeader then
					RecentAllies:InitializeHeader(row, row.elementData or { headerText = row.Text:GetText() })
				end
			end
		end)
	end

	local quickJoin = BetterFriendsFrame and BetterFriendsFrame.QuickJoinFrame
	local quickJoinScrollBox = quickJoin
		and quickJoin.ContentInset
		and quickJoin.ContentInset.ScrollBox
	if HasInitializedScrollBox(quickJoinScrollBox) then
		quickJoinScrollBox:ForEachFrame(function(row)
			self:StyleQuickJoinCard(row)
		end)
	end
end

function FriendsUI:ApplyModernContactSurfaceTheme(surface, palette, themed, externalBackground)
	SafeShow(surface.ContentBackground, not externalBackground)
	ApplyTextureColor(surface.ContentBackground, palette.background)
	if themed or (surface == self.root and self:IsTableActive()) then
		-- Native fades keep a fixed atlas width. A solid tint turns them into
		-- separate rectangles on wider windows; the themed surface fills this area.
		SafeShow(surface.TopFade, false)
		SafeShow(surface.BottomFade, false)
	else
		SafeShow(surface.TopFade, true)
		SafeShow(surface.BottomFade, true)
		ApplyAtlasTexture(surface.TopFade, "friends-frame-toptexbg")
		SetTextureDesaturated(surface.TopFade, false)
		ApplyTextureColor(surface.TopFade, MODERN_BLIZZARD_THEME_COLORS.control)
		ApplyAtlasTexture(surface.BottomFade, "friends-frame-bottomtexbg")
		SetTextureDesaturated(surface.BottomFade, false)
		ApplyTextureColor(surface.BottomFade, MODERN_BLIZZARD_THEME_COLORS.control)
	end
end

function FriendsUI:ApplyTheme(theme)
	if not self.root then
		return
	end
	self.currentTheme = theme or self.currentTheme or "blizzard"
	local palette, themed = self:GetModernThemeColors(self.currentTheme)
	local frame = BetterFriendsFrame
	local header = frame and frame.FriendsTabHeader
	local modernActive = self:IsModernActive()
	local battleNetDisplay = header and header.BattlenetFrame
	local SkinEngine = BFL:GetModule("SkinEngine")
	if modernActive and themed and not palette.externalShell and SkinEngine and SkinEngine.StyleBackdrop and frame then
		SkinEngine:StyleBackdrop(frame, palette.background, palette.border)
	end

	local backdrop = frame and frame.BFL_DarkBackdrop
	local externalBackground = self.currentTheme == "msuf" and modernActive and backdrop and backdrop.BFL_MSUFBackdrop
	self:ApplyModernContactSurfaceTheme(self.root, palette, themed, externalBackground)
	local contentInsetTint = self.root.ContentInsetTint
	if not contentInsetTint then
		contentInsetTint = self.root:CreateTexture(nil, "BACKGROUND", nil, 1)
		self.root.ContentInsetTint = contentInsetTint
	end
	ApplySolidTextureColor(contentInsetTint, palette.inset)
	SafeShow(contentInsetTint, themed)
	if self.root.FilterBar and self.root.FilterBar.Background then
		ApplySolidTextureColor(self.root.FilterBar.Background, palette.surface)
		SafeShow(self.root.FilterBar.Background, themed)
	end
	if battleNetDisplay then
		self:ApplyBattleNetHeaderTheme(self.root.BattleNetBar, battleNetDisplay, header and header.StatusDropdown, palette, modernActive and themed)
	end
	ApplyTextureColor(self.root.TopDivider, themed and palette.border or MODERN_BLIZZARD_THEME_COLORS.border)
	ApplyTextureColor(self.root.BottomDivider, themed and palette.border or MODERN_BLIZZARD_THEME_COLORS.border)

	if modernActive then
		ApplyModernOwnedSurface(self.root.BattleNetBar, palette.surface, false)
		SafeShow(self.root.BattleNetBar.BFL_DarkBackdrop, false)
		ApplyModernControlTheme(header and header.SearchBox, palette, themed)
	end
	ApplyModernControlTheme(self.root.FilterBar and self.root.FilterBar.FilterDropdown, palette, themed)
	ApplyModernControlTheme(self.root.FilterBar and self.root.FilterBar.RecentFilterDropdown, palette, themed)
	ApplyModernControlTheme(self.root.FilterBar and self.root.FilterBar.SortButton, palette, themed)
	ApplyModernControlTheme(self.root.BottomActionBar and self.root.BottomActionBar.AddFriendButton, palette, themed)
	ApplyModernControlTheme(
		self.root.RequestsFrame and self.root.RequestsFrame.RealIDWarning and self.root.RequestsFrame.RealIDWarning.ContinueButton,
		palette,
		themed
	)
	if modernActive then
		local StreamerMode = BFL.StreamerMode or BFL:GetModule("StreamerMode")
		local streamerActive = StreamerMode and StreamerMode.IsActive and StreamerMode:IsActive()
		self:RefreshBattleTag()
		ApplyThemedFontColor(
			battleNetDisplay,
			battleNetDisplay and battleNetDisplay.Tag,
			palette.battleTagText or (streamerActive and palette.text) or MODERN_WHITE,
			themed
		)
		ApplyThemedFontColor(
			battleNetDisplay,
			battleNetDisplay and battleNetDisplay.UnavailableLabel,
			palette.disabledText,
			themed
		)
		ApplyThemedFontColor(
			header and header.SearchBox,
			header and header.SearchBox and header.SearchBox.Instructions,
			palette.disabledText,
			themed
		)
	end
	ApplyTextureColor(
		header and header.SearchBox and header.SearchBox.searchIcon,
		modernActive and themed and OpaqueThemeColor(palette.accent) or MODERN_BLIZZARD_THEME_COLORS.control
	)

	local StreamerMode = BFL.StreamerMode or BFL:GetModule("StreamerMode")
	if modernActive and StreamerMode and StreamerMode.ApplyToggleButtonVisualState then
		StreamerMode:ApplyToggleButtonVisualState()
	end
	self:ApplyModernVisibleControlTheme(palette, modernActive and themed)

	local warning = self.root.RequestsFrame and self.root.RequestsFrame.RealIDWarning
	self:ApplyRealIDWarningTheme(palette, self.currentTheme)
	ApplyThemedFontColor(self.root, self.root.FriendsDisabledText, palette.disabledText, themed)
	ApplyThemedFontColor(self.root.RequestsFrame, self.root.RequestsFrame and self.root.RequestsFrame.EmptyLabel, palette.disabledText, themed)
	ApplyThemedFontColor(warning, warning and warning.Text, palette.text, themed)
	local skinSideTabs = themed and not palette.preserveNativeSideTabs
	for _, definition in ipairs(SECTION_DEFINITIONS) do
		local tab = definition.tab
		if tab then
			local selected = self.selectedSection == definition.id
			ApplyModernSideTabTheme(tab, skinSideTabs and palette or MODERN_BLIZZARD_THEME_COLORS, skinSideTabs, selected)
			ApplySectionIcon(GetSideTabIcon(tab), definition, selected)
			ApplyThemedFontColor(tab, tab.Count, palette.accent, skinSideTabs)
		end
	end
	self:LayoutNavigationTabs(nil, skinSideTabs)
	self:RefreshModernThemeRows()
	if modernActive and BetterFriendsFrame then
		self:ApplyModernPortrait()
		-- A style change lays out the selected section after the theme pass.
		if not self.applyingStyle then
			self:ApplyModernContentLayout(self.selectedSection or "friends", true)
		end
	end
	if modernActive and self.currentTheme == "elvui" then
		-- ThemeManager applies BFL's geometry after ElvUI's addon callback. Let
		-- ElvUI own the final visual pass without recursively re-running themes.
		local ElvUISkin = BFL:GetModule("ElvUISkin")
		if ElvUISkin and ElvUISkin.RefreshModernSkin then
			ElvUISkin:RefreshModernSkin()
		end
	end
	self:RefreshFriendsFriendsFrame()
end

function FriendsUI:GetFriendCardControlOffsets(
	controlRowHeight,
	actionSize,
	gameIconSize,
	nameContentHeight,
	fullWidthTagRows
)
	local FriendsList = BFL:GetModule("FriendsList")
	if not (FriendsList and FriendsList.GetFriendControlTopOffsetForLayout) then
		return 0, 1
	end
	return FriendsList:GetFriendControlTopOffsetForLayout(
		controlRowHeight,
		actionSize,
		nameContentHeight,
		fullWidthTagRows
	), FriendsList:GetFriendControlTopOffsetForLayout(
		controlRowHeight,
		gameIconSize,
		nameContentHeight,
		fullWidthTagRows
	)
end

function FriendsUI:GetFriendCardActionIconSize(actionSize)
	actionSize = math.max(1, tonumber(actionSize) or 1)
	return math.min(24, math.max(1, actionSize - 4))
end

function FriendsUI:GetFriendCardGroupState(friend)
	if BFL:IsSecret(friend) or type(friend) ~= "table" or (issecrettable and issecrettable(friend)) then return false end
	local guid, account = friend.guid, friend.gameAccountInfo
	if BFL:IsSecret(guid) then return false end
	if not guid and type(account) == "table" and not BFL:IsSecret(account)
		and not (issecrettable and issecrettable(account)) then
		guid = account.playerGuid
	end
	if BFL:IsSecret(guid) or type(guid) ~= "string" or not (C_SocialQueue and C_SocialQueue.IsSystemSupported
		and C_SocialQueue.GetGroupForPlayer and C_SocialQueue.IsSystemSupported()) then
		return false
	end
	local ok, group = pcall(C_SocialQueue.GetGroupForPlayer, guid)
	return ok and not BFL:IsSecret(group) and group ~= nil
end

function FriendsUI:EnsureTravelPassArt(button)
	if not button.bflLazyTravelPassArt then return end
	if not button.PushedTexture then
		local texture = button:CreateTexture(nil, "BORDER")
		texture:SetAllPoints(button)
		button:SetPushedTexture(texture)
		button.PushedTexture = texture
	end
	if not button.HighlightTexture then
		local texture = button:CreateTexture(nil, "HIGHLIGHT")
		texture:SetAllPoints(button)
		texture:SetBlendMode("ADD")
		button:SetHighlightTexture(texture)
		button.HighlightTexture = texture
	end
end

local function CreateCardTint(button, sublevel)
	local mask = button.BFL_CardTintMask
	if not mask then
		mask = button:CreateMaskTexture(nil, "BACKGROUND", nil, -8)
		mask:SetAllPoints(button)
		button.BFL_CardTintMask = mask
	end
	local tint = button:CreateTexture(nil, "BACKGROUND", nil, sublevel)
	tint:SetAllPoints(button)
	tint:AddMaskTexture(mask)
	return tint
end

function FriendsUI:StyleFriendCard(button, settings, displayFriend)
	if not self:IsModernActive() or not button then
		return
	end
	local isSelf = button.bflSelfRow == true
	local friend = displayFriend or button.friendData
	local db = settings or GetDB()
	local palette, themed = self:GetModernThemeColors()
	local FriendsList = BFL:GetModule("FriendsList")
	local factionTint = db and db.showFactionBg and FriendsList
		and FriendsList:GetFactionBackgroundColor(friend, FriendsList.playerFaction)
	button.BFL_FriendFactionColor = factionTint or nil
	local atlas = "friends-card-default"
	if friend and friend.connected == false then
		-- The disabled atlas has dark side edges that show through flat theme tints.
		local flatOfflineCard = self.currentTheme == "msuf" or self.currentTheme == "atrocity"
		atlas = flatOfflineCard and "friends-card-default" or "friends-card-disabled"
	elseif isSelf or (friend and friend.type == "bnet") then
		local titleLevel = Enum and Enum.BattleNetFriendLevel and Enum.BattleNetFriendLevel.Title
		atlas = not isSelf and titleLevel and friend.friendLevel == titleLevel and "friends-card-default" or "friends-card-battleNet"
	end
	if button.CardBackground then
		ApplyAtlasTexture(button.CardBackground, atlas)
		local tint = themed and GetAtlasTint(palette.surface) or { 1, 1, 1, 1 }
		SetTextureDesaturated(button.CardBackground, themed)
		ApplyTextureColor(button.CardBackground, tint)
		-- Keep the faction color behind Blizzard's card surface. The surface
		-- remains dominant and therefore preserves contrast for ARTWORK text.
		button.CardBackground:SetAlpha(factionTint and (themed and 0.68 or 0.76) or 1)
	end
	if button.bflHasCardTint then
		if factionTint and not button.FactionTint then
			button.FactionTint = CreateCardTint(button, -8)
		end
		if themed and not button.ThemeTint then
			button.ThemeTint = CreateCardTint(button, -6)
		end
		if button.BFL_CardTintMask then
			ApplyAtlasTexture(button.BFL_CardTintMask, atlas)
		end
	end
	if button.ThemeTint then
		if themed then
			ApplySolidTextureColor(button.ThemeTint, palette.surface)
			button.ThemeTint:Show()
		else
			button.ThemeTint:Hide()
		end
	end
	if button.FactionTint then
		if factionTint then
			if button.FactionTint.SetBlendMode then
				button.FactionTint:SetBlendMode("BLEND")
			end
			button.FactionTint:SetColorTexture(factionTint[1], factionTint[2], factionTint[3], 1)
			button.FactionTint:SetAlpha(1)
			button.FactionTint:Show()
		else
			button.FactionTint:Hide()
		end
	end
	if button.background then
		-- Modern faction color is clipped into the native card silhouette above.
		-- Never cover it with the legacy flat-color compatibility region.
		button.background:SetColorTexture(0, 0, 0, 0)
	end
	local highlight = button.highlight or (button.GetHighlightTexture and button:GetHighlightTexture())
	if highlight then
		highlight:SetDesaturated(themed)
		ApplyTextureColor(highlight, themed and palette.selected or MODERN_BLIZZARD_THEME_COLORS.selected)
	end
	local actionButton = button.travelPassButton
	if actionButton then
		local rowHeight = button.GetHeight and button:GetHeight() or 40
		if not rowHeight or rowHeight <= 0 then
			rowHeight = 40
		end
		local controlRowHeight = button.bflControlRowHeight or rowHeight
		local actionSize = math.min(34, math.max(1, math.floor(controlRowHeight * 0.94)))
		local gameIconSize = math.min(20, math.max(1, math.floor(controlRowHeight * 0.82)))
		local FriendsList = BFL:GetModule("FriendsList")
		if FriendsList and FriendsList.GetFriendControlSizesForLayout then
			local _, sharedGameIconSize, sharedActionSize = FriendsList:GetFriendControlSizesForLayout(
				controlRowHeight,
				true
			)
			actionSize = sharedActionSize
			gameIconSize = sharedGameIconSize
		end
		local fullWidthTagRows = button.lastFullWidthTagRows == true
		local actionYOffset, gameIconYOffset = self:GetFriendCardControlOffsets(
			controlRowHeight,
			actionSize,
			gameIconSize,
			button.bflNameContentHeight,
			fullWidthTagRows
		)
		local skinInviteButton = themed and not palette.preserveNativeInviteButtons
		actionButton.BFL_DarkForceFlatButton = skinInviteButton and true or nil
		actionButton.friendData = not isSelf and friend or nil
		actionButton.friendIndex = not isSelf and friend and friend.index or nil
		actionButton.bflFriendAction = button.bflFriendAction
		actionButton:SetSize(actionSize, actionSize)
		actionButton:ClearAllPoints()
		actionButton:SetPoint("TOPRIGHT", button, "TOPRIGHT", -4, actionYOffset)
		local isInGroup = not isSelf and self:GetFriendCardGroupState(friend)
		button.bflFriendCardInGroup = isInGroup
		local enabled = not isSelf and friend and friend.connected == true and (friend.type ~= "bnet" or friend.canInvite == true)
		if enabled then self:EnsureTravelPassArt(actionButton, false) end
		ApplyAtlasTexture(actionButton.NormalTexture, "common-button-tertiary-square-normal")
		ApplyAtlasTexture(actionButton.PushedTexture, "common-button-tertiary-square-pressed")
		ApplyAtlasTexture(actionButton.DisabledTexture, "common-button-tertiary-square-normal")
		ApplyAtlasTexture(actionButton.HighlightTexture, "common-button-tertiary-square-normal")
		for _, texture in ipairs({
			actionButton.NormalTexture,
			actionButton.PushedTexture,
			actionButton.DisabledTexture,
			actionButton.HighlightTexture,
		}) do
			if texture and texture.SetSize then
				texture:SetSize(actionSize, actionSize)
			end
		end
		SetTextureDesaturated(actionButton.NormalTexture, skinInviteButton)
		SetTextureDesaturated(actionButton.PushedTexture, skinInviteButton)
		SetTextureDesaturated(actionButton.DisabledTexture, skinInviteButton)
		SetTextureDesaturated(actionButton.HighlightTexture, skinInviteButton)
		local controlTint = skinInviteButton and GetAtlasTint(palette.control) or MODERN_BLIZZARD_THEME_COLORS.control
		ApplyTextureColor(actionButton.NormalTexture, controlTint)
		ApplyTextureColor(actionButton.PushedTexture, skinInviteButton and GetAtlasTint(palette.selected) or controlTint)
		ApplyTextureColor(actionButton.DisabledTexture, controlTint)
		ApplyTextureColor(actionButton.HighlightTexture, skinInviteButton and palette.hover or MODERN_BLIZZARD_THEME_COLORS.control)

		actionButton:SetEnabled(enabled == true)
		if actionButton.ActionIcon then
			local atlas = isInGroup and "friends-icon-friendsInGroup" or "friends-icon-friendsAvailable"
			if not enabled then
				atlas = atlas .. "-dis"
			end
			ApplyAtlasTexture(actionButton.ActionIcon, atlas)
			-- Keep two pixels of artwork inset on every side. The native 24px glyph
			-- otherwise extends beyond the 22px Compact action-button surface.
			local actionIconSize = self:GetFriendCardActionIconSize(actionSize)
			actionButton.ActionIcon:SetSize(actionIconSize, actionIconSize)
			SetTextureDesaturated(actionButton.ActionIcon, skinInviteButton)
			ApplyTextureColor(
				actionButton.ActionIcon,
				skinInviteButton and (enabled and OpaqueThemeColor(palette.accent) or palette.disabledText)
					or MODERN_BLIZZARD_THEME_COLORS.control
			)
		end
		if isSelf then actionButton:Hide() else actionButton:Show() end
		if button.gameIcon then
			button.gameIcon:SetSize(gameIconSize, gameIconSize)
			button.gameIcon:ClearAllPoints()
			button.gameIcon:SetPoint(
				"TOPRIGHT",
				button,
				"TOPRIGHT",
				-(actionSize + 10 + (button.bflGameIconExtraWidth or 0)),
				gameIconYOffset
			)
		end
	end
	-- FriendsList owns row height and the top-down text stack. Modern styling
	-- must not replace that calculated extent with the old 70/46px presets.
	if self.currentTheme == "elvui" then
		local ElvUISkin = BFL:GetModule("ElvUISkin")
		if ElvUISkin and ElvUISkin:IsSkinEnabled() then
			ElvUISkin:SkinModernSocialCard(ElvUISkin.ElvUISkinProxy, button)
		end
	elseif palette.skinFriendCardSurface then
		local EllesmereUISkin = BFL:GetModule("EllesmereUISkin")
		if EllesmereUISkin and EllesmereUISkin.SkinModernFriendCard then
			EllesmereUISkin:SkinModernFriendCard(button, factionTint)
		end
	end
end

function FriendsUI:StyleQuickJoinCard(button)
	if not button then
		return
	end

	local modern = self:IsModernActive()
	local background = button.Background
	local highlight = button.Highlight
	local selected = button.Selected
	button.BFL_ModernQuickJoinCard = modern and true or nil

	if not modern then
		-- The Retail Legacy layout intentionally keeps BFL's compact flat card.
		-- Restore it explicitly after a live switch away from Modern.
		if background then
			background:ClearAllPoints()
			background:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
			background:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
			background:SetColorTexture(0.1, 0.1, 0.1, 0.5)
			SetTextureDesaturated(background, false)
			ApplyTextureColor(background, MODERN_BLIZZARD_THEME_COLORS.control)
			background:Show()
		end
		for _, texture in ipairs({ highlight, selected }) do
			if texture then
				texture:ClearAllPoints()
				texture:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
				texture:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
				texture:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
				texture:SetTexCoord(0, 1, 0, 1)
				SetTextureDesaturated(texture, false)
			end
		end
		ApplyTextureColor(highlight, MODERN_BLIZZARD_THEME_COLORS.control)
		ApplyTextureColor(selected, MODERN_BLIZZARD_THEME_COLORS.accent)
		if highlight then
			highlight:SetAlpha(0.5)
		end
		if selected then
			selected:SetAlpha(0.8)
		end
		return
	end

	-- Retail 12.1 SocialUI uses a dedicated Quick Join card rather than a flat
	-- row. Reuse that same silhouette so Quick Join belongs to the Friends and
	-- Recent Allies visual family while keeping BFL's richer card contents.
	local palette, themed = self:GetModernThemeColors()
	if background then
		background:ClearAllPoints()
		background:SetAllPoints(button)
		ApplyAtlasTexture(background, "friends-card-quickJoin")
		ApplyModernAtlasColor(background, palette.surface, themed)
		background:SetAlpha(1)
		background:Show()
	end
	for _, texture in ipairs({ highlight, selected }) do
		if texture then
			texture:ClearAllPoints()
			texture:SetAllPoints(button)
			ApplyAtlasTexture(texture, "friends-card-quickJoin-selected")
			SetTextureDesaturated(texture, themed)
		end
	end
	ApplyTextureColor(
		highlight,
		themed and palette.hover or MODERN_BLIZZARD_THEME_COLORS.selected
	)
	ApplyTextureColor(
		selected,
		themed and palette.selected or MODERN_BLIZZARD_THEME_COLORS.selected
	)
	if highlight then
		highlight:SetAlpha(themed and 1 or 0.5)
	end
	if selected then
		selected:SetAlpha(1)
	end
	-- A row may already own a Legacy dark backdrop during a live style switch.
	-- The native card is the Modern surface, so never cover it with that flat row.
	SafeShow(button.BFL_DarkBackdrop, false)
end

local GROUP_HEADER_ATLAS = "common-button-list-collapseExpand"
local TAG_HEADER_NEUTRAL_TEXTURE = "Interface\\AddOns\\BetterFriendlist\\Textures\\Skinning\\tag-group-header-neutral.tga"
local TAG_HEADER_ART_INSET = 2

local function ApplyTagHeaderArt(button, texture, useNeutral)
	if not texture then return end
	if not useNeutral then
		if texture._bflNeutralTagHeader then
			BFL.SetTextureOrAtlas(texture, GROUP_HEADER_ATLAS, nil, false)
			texture:ClearAllPoints()
			texture:SetAllPoints(button)
			texture._bflNeutralTagHeader = nil
		end
		return
	end
	if texture._bflNeutralTagHeader or texture:GetAtlas() ~= GROUP_HEADER_ATLAS then return end

	if not texture.SetTextureSliceMargins then return end
	local atlas = BFL.GetAtlasInfo(GROUP_HEADER_ATLAS)
	local slice = atlas and atlas.sliceData
	if texture:SetTexture(TAG_HEADER_NEUTRAL_TEXTURE) == false then
		BFL.SetTextureOrAtlas(texture, GROUP_HEADER_ATLAS, nil, false)
		return
	end
	-- Keep the original alpha and bevels. The uniform center is expanded for
	-- renderers that stretch the texture, and the bottom of the file is padding.
	texture:SetTexCoord(0, 1, 0, 22 / 32)
	if slice then
		texture:SetTextureSliceMargins(slice.marginLeft, slice.marginTop, slice.marginRight, slice.marginBottom)
		if slice.sliceMode ~= nil then texture:SetTextureSliceMode(slice.sliceMode) end
	else
		-- The imported art still needs fixed-width edges if atlas metadata is unavailable.
		texture:SetTextureSliceMargins(6, 4, 6, 4)
	end
	-- The atlas leaves a gutter inside the header's hit area. A standalone
	-- texture fills the whole area unless its visible bounds are inset.
	texture:ClearAllPoints()
	texture:SetPoint("TOPLEFT", button, "TOPLEFT", TAG_HEADER_ART_INSET, -TAG_HEADER_ART_INSET)
	texture:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -TAG_HEADER_ART_INSET, TAG_HEADER_ART_INSET)
	texture._bflNeutralTagHeader = true
end

function FriendsUI:StyleGroupHeader(button)
	if not button then return end
	local sample = button.elementData and button.elementData.sampleColors
	local groups = not sample and button.groupId and BFL:GetModule("Groups")
	local background = sample and sample.backgroundColor or groups and groups:GetHeaderBackground(button.groupId)
	local tint = button._bflTagHeaderColor
	if background then
		tint = button._bflCustomHeaderTint or {}
		tint[1], tint[2], tint[3], tint[4] = background.r, background.g, background.b, background.a or 1
		button._bflCustomHeaderTint = tint
	end
	button._bflGroupHeaderTint = tint
	if not self:IsModernActive() then
		if button.BG and (tint or button._bflTagHeaderTinted) then
			ApplyTextureColor(button.BG, tint or MODERN_BLIZZARD_THEME_COLORS.control)
			button._bflTagHeaderTinted = tint ~= nil
		end
		return
	end
	button:SetHeight(24)
	local palette, themed = self:GetModernThemeColors()
	local skinGroupHeader = themed and not palette.preserveNativeGroupHeaders
	local collapsed = button.elementData and button.elementData.collapsed == true
	SafeShow(button.RightArrow, false)
	SafeShow(button.DownArrow, false)
	if button.CollapseButton then
		SafeShow(button.CollapseButton, button._bflCollapseButtonShown ~= false)
		if
			button.CollapseButton.UpdateCollapsedState
			and button._bflCollapseButtonState ~= collapsed
		then
			button.CollapseButton:UpdateCollapsedState(collapsed)
		end
	end
	-- Text geometry is resolved once by FriendsList. Re-anchoring CountText to
	-- both HeaderText and CollapseButton here would recreate the constrained
	-- FontFamily layout that can hang Retail 12.1 with many group headers.
	-- Tint a neutral copy of the native art without adding a layer.
	local nativeTone = tint or (skinGroupHeader and GetAtlasTint(palette.surface)) or MODERN_BLIZZARD_THEME_COLORS.control
	local desaturate = skinGroupHeader and not tint
	local normal = button:GetNormalTexture()
	local pushed = button:GetPushedTexture()
	ApplyTagHeaderArt(button, normal, tint ~= nil)
	ApplyTagHeaderArt(button, pushed, tint ~= nil)
	if normal then
		normal:SetDesaturated(desaturate)
		ApplyTextureColor(normal, nativeTone)
		normal:SetAlpha(1)
	end
	local highlight = button:GetHighlightTexture()
	if highlight then
		highlight:SetDesaturated(false)
		ApplyTextureColor(highlight, MODERN_BLIZZARD_THEME_COLORS.control)
		highlight:SetAlpha(skinGroupHeader and 0 or 0.4)
	end
	if pushed then
		pushed:SetDesaturated(desaturate)
		ApplyTextureColor(pushed, nativeTone)
		pushed:SetAlpha(1)
	end
	if button.ThemeTint then
		button.ThemeTint:Hide()
	end
end

function FriendsUI:StyleRequestCard(button)
	if not button or not button.Background then
		return
	end
	local palette, themed = self:GetModernThemeColors()
	ApplyThemedFontColor(button, button.RequestTimestamp, palette.text, themed)
	ApplyThemedFontColor(button, button.Name, palette.text, themed)
	ApplyThemedFontColor(button, button.FriendType, palette.disabledText, themed)
	SetTextureDesaturated(button.Background, themed)
	ApplyTextureColor(button.Background, themed and GetAtlasTint(palette.surface) or MODERN_BLIZZARD_THEME_COLORS.control)
	if button.ThemeTintMask then
		ApplyAtlasTexture(button.ThemeTintMask, "friends-card-battleNet")
	end
	if button.ThemeTint then
		if themed then
			ApplySolidTextureColor(button.ThemeTint, palette.surface)
			button.ThemeTint:Show()
		else
			button.ThemeTint:Hide()
		end
	end
	local accept = button.AcceptButton
	if accept then
		SetTextureDesaturated(accept.NormalTexture or (accept.GetNormalTexture and accept:GetNormalTexture()), themed)
		SetTextureDesaturated(accept.PushedTexture or (accept.GetPushedTexture and accept:GetPushedTexture()), themed)
		SetTextureDesaturated(accept.HighlightTexture or (accept.GetHighlightTexture and accept:GetHighlightTexture()), themed)
		local controlTint = themed and GetAtlasTint(palette.control) or MODERN_BLIZZARD_THEME_COLORS.control
		ApplyTextureColor(accept.NormalTexture or (accept.GetNormalTexture and accept:GetNormalTexture()), controlTint)
		ApplyTextureColor(
			accept.PushedTexture or (accept.GetPushedTexture and accept:GetPushedTexture()),
			themed and GetAtlasTint(palette.selected) or controlTint
		)
		ApplyTextureColor(
			accept.HighlightTexture or (accept.GetHighlightTexture and accept:GetHighlightTexture()),
			themed and palette.hover or MODERN_BLIZZARD_THEME_COLORS.control
		)
	end
	local highlight = button.GetHighlightTexture and button:GetHighlightTexture()
	if highlight then
		highlight:SetDesaturated(themed)
		ApplyTextureColor(highlight, themed and palette.selected or MODERN_BLIZZARD_THEME_COLORS.selected)
	end
end

function FriendsUI:StyleRequestHeader(button)
	if not button then
		return
	end
	local palette, themed = self:GetModernThemeColors()
	local normal = button.GetNormalTexture and button:GetNormalTexture()
	SetTextureDesaturated(normal, themed)
	ApplyTextureColor(normal, themed and GetAtlasTint(palette.surface) or MODERN_BLIZZARD_THEME_COLORS.control)
	ApplyThemedFontColor(button, button.ButtonText, palette.text, themed)
end

local function HideCoveredMapQuestTooltip(tooltip)
	local frame = BetterFriendsFrame
	local map = WorldMapFrame
	if not (frame and frame:IsVisible() and map and map:IsVisible()) then
		return
	end

	local owner = tooltip:GetOwner()
	if BFL:IsSecret(owner) or not owner or (owner.IsForbidden and owner:IsForbidden()) then
		return
	end
	if owner.owningMap ~= map or owner.pinTemplate ~= "QuestBlobPinTemplate" then
		return
	end

	-- Quest areas refresh their tooltip from map coordinates, even if another
	-- window has mouse focus. Use the foremost focus so the map still works on top.
	local focus = GetMouseFoci()[1]
	while not BFL:IsSecret(focus) and focus do
		if focus == frame then
			tooltip:Hide()
			return
		end
		if focus.IsForbidden and focus:IsForbidden() then
			return
		end
		focus = focus:GetParent()
	end
end

function FriendsUI:Initialize()
	if GameTooltip and GetMouseFoci then
		-- The map calls Show again even for a tooltip that is already visible.
		hooksecurefunc(GameTooltip, "Show", HideCoveredMapQuestTooltip)
	end
	if not BFL.IsMainline then
		self.appliedStyle = STYLE_LEGACY
		return
	end
	pcall(function()
		BFL:RegisterEventCallback("SOCIAL_UI_SYSTEM_STATUS_UPDATED", function()
			self:EnsureSocialUIRedirects()
			if BetterFriendsFrame and BetterFriendsFrame:IsShown() then
				self:ApplyEffectiveStyle("social-ui-status")
			else
				self.effectiveStyleDirty = true
			end
			local Settings = BFL:GetModule("Settings")
			if Settings and Settings.RefreshGeneralTab then
				Settings:RefreshGeneralTab()
			end
		end, 10)
	end)
	pcall(function()
		BFL:RegisterEventCallback("GAME_RULES_CHANGED", function()
			self:OnGameRulesChanged()
		end, 10)
	end)
	if C_PartyInfo and type(C_PartyInfo.IsRaidListSupported) == "function" then
		pcall(function()
			BFL:RegisterEventCallback("SOCIAL_UI_RAID_LIST_SYSTEM_STATUS_UPDATED", function()
				self:OnGameRulesChanged()
			end, 10)
		end)
	end
	for _, event in ipairs({ "ALERT_AGE_VERIFICATION_RESTRICTED", "CHAT_DISABLED_CHANGED" }) do
		pcall(function()
			BFL:RegisterEventCallback(event, function()
				-- Menus evaluate the restriction live when opened; refresh owned rows
				-- as well so no stale chat action survives a synchronous state change.
				if BFL.ForceRefreshFriendsList then
					BFL:ForceRefreshFriendsList()
				end
			end, 10)
		end)
	end
	BFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", function()
		if self.pendingNavigationRefresh then
			self.pendingNavigationRefresh = nil
			self:OnGameRulesChanged()
		end
		if self.pendingStyle then
			if BetterFriendsFrame and BetterFriendsFrame:IsShown() then
				self:ApplyEffectiveStyle("combat-ended")
			else
				self.effectiveStyleDirty = true
			end
		end
	end, 10)
	BFL:RegisterEventCallback("BN_FRIEND_INVITE_LIST_INITIALIZED", function()
		self:ScheduleRequestsRefresh(false)
	end, 20)
	BFL:RegisterEventCallback("BN_FRIEND_INVITE_ADDED", function()
		self:ScheduleRequestsRefresh(true)
	end, 20)
	BFL:RegisterEventCallback("BN_FRIEND_INVITE_REMOVED", function()
		self:ScheduleRequestsRefresh(false)
	end, 20)
	for _, event in ipairs({ "BN_INFO_CHANGED", "BN_CONNECTED", "BN_DISCONNECTED" }) do
		BFL:RegisterEventCallback(event, function()
			self:RefreshBattleTag()
		end, 20)
	end
	BFL:RegisterEventCallback("GROUP_ROSTER_UPDATE", function()
		self:RefreshStoryRaidTabState()
	end, 80)
	for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_DIFFICULTY_CHANGED", "UPDATE_INSTANCE_INFO" }) do
		BFL:RegisterEventCallback(event, function()
			self:RefreshStoryRaidTabState()
		end, 80)
	end
	if EventRegistry and EventRegistry.RegisterCallback and not self.textScaleCallbackRegistered then
		EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated", self.OnTextScaleUpdated, self)
		self.textScaleCallbackRegistered = true
	end
	BFL:RegisterEventCallback("ADDON_LOADED", function(loadedAddOn)
		if loadedAddOn == "Blizzard_SocialUI" or loadedAddOn == "Blizzard_SocialUIShared" then
			self:InstallSocialUIRedirects()
		elseif loadedAddOn == "Blizzard_FriendsFrame" then
			self:InstallFriendsFriendsFrameHook()
		end
	end, 80)
	C_Timer.After(0, function()
		self:InstallTabHooks()
		self:EnsureSocialUIRedirects()
		self:InstallFriendsFriendsFrameHook()
		if BetterFriendsFrame then self:InitializeFriendsWindow(BetterFriendsFrame) end
	end)
end

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}

BFL.DeferredViewsSources.FriendsUI = function()
	return ApplyAtlasTexture, ApplyModernAtlasColor, ApplyModernControlTheme, ApplyTextureColor,
		ApplyThemedFontColor, AreFriendsDisabled, GetDB, GetL, IsLayoutFrame, MODERN_BLIZZARD_THEME_COLORS,
		MODERN_SCROLL_BOX_RIGHT_INSET, OpaqueThemeColor, RestoreFrameState, SECTION_BY_ID, STYLE_LEGACY, SafeShow,
		SetTextureDesaturated
end

BFL.FriendsUIQASources = function()
	return ApplyAtlasTexture, ApplySectionIcon, CUSTOM_TAB_ICON_ACTIVE_COLOR, CUSTOM_TAB_ICON_INACTIVE_COLOR,
		FRIENDS_RESTRICTED_SECTIONS, GetControlFontString, GetDB, GetL, LEGACY_HEADER_DROPDOWN_FIELDS,
		LEGACY_LAYOUT_KEY, MODERN_BLIZZARD_THEME_COLORS, MODERN_LAYOUT_KEY, MODERN_THEMED_PORTRAIT_OFFSET_X,
		MODERN_THEMED_PORTRAIT_OFFSET_Y, MODERN_THEMED_PORTRAIT_SIZE, MODERN_THEMED_SIDE_TAB_WIDTH, SECTION_BY_ID,
		SECTION_DEFINITIONS, STYLE_LEGACY, STYLE_MODERN
end

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.FriendsUIWindow = function()
	return ApplyAtlasTexture, ApplyBattleNetActionTheme, ApplySectionIcon, ApplySolidTextureColor,
		GetDB, GetL, GetSideTabIcon, SECTION_BY_ID, SECTION_DEFINITIONS, STYLE_MODERN,
		STYLE_TABLE, SafeShow
end

BFL.DeferredViewsSources.FriendRequests = function()
	return ApplyAtlasTexture, ApplyThemedFontColor, GetL, MODERN_SCROLL_BOX_RIGHT_INSET
end
