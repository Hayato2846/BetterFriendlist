-- lua tools/BFL-AtrocitySkinSmoke.lua <repo>
local root = arg[1] or "."

local function NewArt()
	local art = {}
	function art:Hide() self.shown = false end
	function art:Show() self.shown = true end
	function art:EnableMouse(enabled) self.mouseEnabled = enabled end
	function art:SetAllPoints() end
	function art:GetFrameLevel() return 5 end
	function art:SetFrameLevel(level) self.level = level end
	function art:SetAlpha(alpha) self.alpha = alpha end
	function art:SetBackdropBorderColor(...) self.border = { ... } end
	function art:SetTexture(icon) self.icon = icon end
	function art:SetVertexColor(...) self.color = { ... } end
	function art:GetVertexColor() return table.unpack(self.color) end
	art.CreateTexture = NewArt
	return art
end

local function NewBFL(addon, mainline)
	local timers = {}
	local env = setmetatable({
		atrocityEssentials = addon,
		BetterFriendlistDB = { theme = "atrocity" },
		CreateFrame = NewArt,
		unpack = table.unpack,
		GetLocale = function() return "enUS" end,
		InCombatLockdown = function() return false end,
		C_Timer = { NewTimer = function(_, callback)
			timers[#timers + 1] = callback
			return {}
		end },
	}, { __index = _G })
	env._G = env
	local BFL = { IsMainline = mainline, modules = {}, events = {} }
	function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
	function BFL:GetModule(name) return self.modules[name] end
	function BFL:RegisterEventCallback(event, callback) self.events[event] = callback end
	function BFL:Load(path)
		assert(loadfile(root .. "/" .. path, "t", env))("BetterFriendlist", self)
	end
	BFL:Load("Modules/AtrocitySkin.lua")
	BFL:Load("Modules/ThemeManager.lua")
	BFL.BUILTIN_SKIN_ADDON = "BetterFriendlist_BuiltinSkin"
	function BFL:LoadOnDemandAddOn(name)
		assert(name == self.BUILTIN_SKIN_ADDON)
		self.modules.SkinEngine = {}
		self.modules.DarkTheme = { Apply = function() end, Remove = function() end }
		return true
	end
	return BFL, env, timers
end

local function LegacySkin(active, enabled)
	local skins = {
		palette = { hover = { 0.9, 0.9, 0.9 }, brand = { 0.2, 0.5, 0.8 } },
		Backdrop = NewArt,
	}
	function skins:IsActive()
		assert(self == skins, "legacy method must receive its receiver")
		return active
	end
	return {
		NS = { Skins = skins, db = { profile = { BlizzardSkinning = {
			BackdropColor = { 0.1, 0.2, 0.3, 1 },
			Frames = { Skins = { BetterFriendlist = enabled } },
		} } } },
	}
end

local legacy = LegacySkin(true, false)
local BFL = NewBFL(legacy, true)
local skin = BFL:GetModule("AtrocitySkin")
assert(skin:GetAPI() == legacy.NS.Skins and not skin:IsNativeSkinEnabled())
assert(skin:GetThemeNoticeKey("atrocity") == "SETTINGS_THEME_ATROCITY_LEGACY")
assert(not skin:GetThemeNoticeKey("dark"))
local _, settings = skin:GetPalette()
assert(settings.BackdropColor[1] == 0.1)
assert(skin:GetCloseButtonStyle():find("aesClose.png", 1, true))
assert(skin:GetFont() == nil)
assert(BFL:GetEffectiveTheme() == "atrocity")

local conflict = NewBFL(LegacySkin(true, true), true)
assert(conflict:GetModule("AtrocitySkin"):IsNativeSkinEnabled())
assert(conflict:GetEffectiveTheme() == "blizzard")
assert(conflict:GetModule("AtrocitySkin"):GetThemeNoticeKey("blizzard") == "SETTINGS_THEME_ATROCITY_CONFLICT")
local inactive = NewBFL(LegacySkin(false, true), true)
assert(inactive:GetEffectiveTheme() == "atrocity")
local absent = NewBFL(nil, true)
assert(absent:GetEffectiveTheme() == "blizzard")
assert(not absent:GetModule("AtrocitySkin"):GetThemeNoticeKey("atrocity"))

local publicAddon = LegacySkin(true, true)
local claimCount, dropdownCount, callbackCount = 0, 0, 0
local callback
local style = {
	background = { 0.12, 0.15, 0.2, 1 },
	border = { r = 0.3, g = 0.4, b = 0.5, a = 1 },
	accent = { r = 0.2, g = 0.8, b = 0.7 },
	palette = { hover = { 0.8, 0.8, 0.8 }, control = { 0.22, 0.25, 0.27, 1 }, selectedA = 0.5 },
	font = "Fonts/AES.ttf",
	closeIcon = "AES/close.png",
	arrowIcon = "AES/arrow.png",
}
local public = { version = 1, Backdrop = NewArt, IsSkinningOn = function() return true end }
function public.Claim(name)
	assert(name == "BetterFriendlist")
	claimCount = claimCount + 1
end
function public.GetStyle(...) assert(select("#", ...) == 0); return style end
function public.RegisterCallback(key, handler)
	assert(key == "BFL" and type(handler) == "function")
	callbackCount = callbackCount + 1
	callback = handler
end
function public.DropDown(frame)
	assert(frame.mouseEnabled == false)
	dropdownCount = dropdownCount + 1
	frame.backdrop = NewArt()
end
function public.GetBackdrop(frame) return frame.backdrop end
function public.SetFill(backdrop, ...) backdrop.fill = { ... } end
function public.ArrowTexture(arrow, direction, size)
	assert(direction == "up" and size == 15)
	arrow:SetVertexColor(0.9, 0.9, 0.9, 1)
end
publicAddon.SkinAPI = public

local classic = NewBFL(publicAddon, false)
assert(not classic:GetModule("AtrocitySkin"):GetAPI() and claimCount == 0)
assert(not classic:GetModule("AtrocitySkin"):GetThemeNoticeKey("atrocity"))
public.version = 0
local unsupported = NewBFL(publicAddon, true)
assert(unsupported:GetModule("AtrocitySkin"):IsNativeSkinEnabled() and claimCount == 0)
public.version = 1
local claim = public.Claim
public.Claim = function() return false end
local rejected = NewBFL(publicAddon, true)
assert(rejected:GetModule("AtrocitySkin"):IsNativeSkinEnabled())
public.Claim = claim

local env, timers
BFL, env, timers = NewBFL(publicAddon, true)
skin = BFL:GetModule("AtrocitySkin")
local manager = BFL:GetModule("ThemeManager")
assert(claimCount == 1, "claim must happen during file load")
assert(not skin:IsNativeSkinEnabled() and skin:GetAPI() == public and BFL:GetEffectiveTheme() == "atrocity")
assert(not skin:GetThemeNoticeKey("atrocity"))

BFL:Load("Modules/ThemePalette.lua")
local themePalette = BFL:GetModule("ThemePalette")
local function GetColors()
	local colors = {}
	themePalette:ApplyToColors(colors, {})
	return colors
end
assert(GetColors().panel[1] == 0.12 and GetColors().border[1] == 0.3 and GetColors().accent[2] == 0.8)
assert(skin:GetCloseButtonStyle() == style.closeIcon and skin:GetFont() == style.font)
assert(skin:CreateBackdrop(NewArt()))
local dropdown = NewArt()
local layer = assert(skin:ShowDropdown(dropdown))
assert(layer.backdrop.fill[1] == 0.22 and layer.backdrop.border[1] == 0.3)
local arrow = assert(skin:CreateScrollbarArtwork(NewArt(), "up"))
local thumb = assert(skin:CreateScrollbarArtwork(NewArt()))
assert(arrow.arrow.icon == style.arrowIcon)
skin:PaintScrollbarArtwork(arrow, true, true)
skin:PaintScrollbarArtwork(thumb, true, true)
assert(arrow.arrow.color[2] == 0.8 and thumb.thumb.fill[4] == 0.75)

BFL:Load("Utils/FontManager.lua")
local fonts = BFL.FontManager
local fontTarget = { path = "Fonts/Native.ttf", size = 14, flags = "OUTLINE" }
function fontTarget:GetFont() return self.path, self.size, self.flags end
function fontTarget:SetFont(path, size, flags) self.path, self.size, self.flags = path, size, flags end
env.BetterFriendsFrame = { TitleText = fontTarget }
local fontOverride
BFL.modules.DB = { Get = function(_, key, default)
	if key == "fontWindowTitle" and fontOverride then return fontOverride end
	return default
end }
manager:Initialize()
assert(fontTarget.path == style.font and fontTarget.size == 14)
skin:Initialize()
skin:Initialize()
assert(claimCount == 1 and callbackCount == 1)

local refreshes = 0
BFL.modules.DarkTheme = { Apply = function(_, reason)
	assert(reason == "atrocity-appearance")
	refreshes = refreshes + 1
end }
style = {
	background = { 0.18, 0.22, 0.24 },
	border = { 0.6, 0.5, 0.8 },
	accent = { 0.9, 0.4, 0.5 },
	control = { 0.5, 0.7, 0.9 },
	hover = { 0.8, 0.8, 0.8 },
	font = { path = "Fonts/Alternate.ttf" },
	closeIcon = "AES/newClose.png",
	arrowIcon = "AES/newArrow.png",
}
callback("colors", style)
callback("font", style)
callback("accent", style)
assert(#timers == 1 and refreshes == 0)
local combat = true
env.InCombatLockdown = function() return combat end
table.remove(timers, 1)()
assert(manager.pendingThemeApply and refreshes == 0 and fontTarget.path == "Fonts/AES.ttf")
assert(skin:ShowDropdown(dropdown) == nil and skin:CreateBackdrop(NewArt()) == nil)
combat = false
BFL.events.PLAYER_REGEN_ENABLED()
assert(not manager.pendingThemeApply and refreshes == 1)
assert(fontTarget.path == "Fonts/Alternate.ttf")
assert(GetColors().panel[1] == 0.18 and GetColors().accent[1] == 0.9)
assert(skin:GetCloseButtonStyle() == style.closeIcon)
assert(skin:ShowDropdown(dropdown) == layer and dropdownCount == 1)
assert(layer.backdrop.fill[1] == 0.5 and layer.backdrop.border[1] == 0.6)
skin:PaintScrollbarArtwork(arrow, true, true)
assert(arrow.arrow.icon == style.arrowIcon and arrow.arrow.color[1] == 0.9)

fontOverride = "Fonts/Manual.ttf"
fonts:RefreshWindowFonts()
assert(fontTarget.path == fontOverride)
fontOverride = nil
env.BetterFriendlistDB.theme = "blizzard"
BFL.modules.DarkTheme.Remove = function() end
manager:ApplyCurrentTheme("test-switch")
assert(fontTarget.path == "Fonts/Native.ttf")
callback("accent", style)
table.remove(timers, 1)()
assert(refreshes == 1, "inactive Atrocity theme must not repaint")

io.write("[OK] Atrocity SkinAPI and legacy compatibility smoke passed\n")
