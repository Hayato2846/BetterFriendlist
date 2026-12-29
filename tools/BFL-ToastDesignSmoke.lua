-- lua tools/BFL-ToastDesignSmoke.lua <repo>
-- Exercise the renderer and the real General tab callbacks with no WoW UI.
local root, checks, allocated = arg[1] or ".", 0, 0
local function check(value, message)
	checks = checks + 1
	assert(value, message)
end

local function noop() end
local function widget()
	local w = { scripts = {} }
	function w:CreateFontString() return widget() end
	function w:CreateTexture() return widget() end
	function w:SetScript(key, value) self.scripts[key] = value end
	function w:SetText(value) self.text = value end
	function w:SetPoint(...) self.point = { ... } end
	function w:SetWidth(width) self.width = width end
	function w:SetSize(width, height) self.width, self.height = width, height end
	function w:GetWidth() return self.width end
	function w:GetHeight() return self.height end
	function w:SetScale(value) self.scale = value end
	function w:GetScale() return self.scale or 1 end
	function w:Show() self.shown = true end
	function w:Hide() self.shown = false end
	function w:SetShown(value) self.shown = value end
	function w:SetBackdrop(value) self.backdrop = value end
	function w:SetBackdropColor(...) self.bg = { ... } end
	function w:SetBackdropBorderColor(...) self.edge = { ... } end
	function w:SetColorTexture(...) self.color = { ... } end
	function w:GetTexture() return self.texture end
	function w:SetTexture(value)
		if value == 998 then error("unavailable texture") end
		self.texture, self.atlas = value, nil
		return value ~= 999
	end
	function w:SetTexCoord(...) self.coords = { ... } end
	function w:SetDesaturated(value) self.desaturated = value end
	function w:SetTextColor(...) self.color = { ... } end
	function w:SetFontObject(value) self.font = value end
	function w:SetShadowOffset(...) self.shadow = { ... } end
	function w:SetMaxLines(value) self.maxLines = value end
	function w:SetWordWrap(value) self.wrap = value end
	function w:SetNonSpaceWrap(value) self.nonSpace = value end
	function w:GetStringHeight()
		check(self.wrap and self.maxLines == 0 and self.nonSpace and self.width and self.text ~= "",
			"only measure visible wrapped text after final font, width and text")
		self.measured = (self.measured or 0) + 1
		return self.naturalHeight or 12
	end
	return setmetatable(w, { __index = function(_, k)
		if k:match("^[A-Z]") and not k:match("^BFL") then return noop end
	end })
end

local env = setmetatable({
	UIParent = widget(), STANDARD_TEXT_FONT = "System.ttf", GetLocale = function() return "enUS" end,
	BACKDROP_TOAST_12_12 = { bgFile = "native-bg", edgeFile = "native-edge", edgeSize = 12 },
	BN_TOAST_ONLINE = "Online", BN_TOAST_OFFLINE = "Offline", BFL_LOCALE_ENUS = {},
	LOOKING_FOR_DUNGEON_PVEFRAME = "Dungeon Finder",
	APPLY = "Apply", CANCEL = "Cancel", RESET = "Reset",
	SOUNDKIT = { UI_BNET_TOAST = 9 }, InCombatLockdown = function() return false end,
}, { __index = _G })
env._G = env
env.UIParent:SetSize(1280, 720)
local sounds, clicks = 0, 0
function env.PlaySound(id) assert(id == 9) sounds = sounds + 1 end
local files = {}
function env.PlaySoundFile(file)
	files[#files + 1] = file
	return true
end
local placementButtons = {}
function env.CreateFrame(_, name, parent, template)
	allocated = allocated + 1
	local frame = widget()
	if name then env[name] = frame end
	if template == "UIPanelCloseButton" then parent.testClose = frame end
	if template == "UIPanelButtonTemplate" then
		function frame:SetText(label) placementButtons[label] = self end
	elseif template == "PanelTopTabButtonTemplate" then
		frame.isTopTab, frame.Text = true, widget()
		function frame:Click() if not self.selected then self.scripts.OnClick(self) end end
	end
	return frame
end
function env.PanelTemplates_TabResize(button, padding, size, minimum)
	button:SetWidth(size or math.max(#button.text * 7 + padding, minimum))
end
function env.PanelTemplates_SelectTab(button) button.selected = true end
function env.PanelTemplates_DeselectTab(button) button.selected = false end
local DB, notifications, controls, values = {}, {}, {}, {}
local modules = { DB = DB, Notifications = notifications }
local BFL = { L = env.BFL_LOCALE_ENUS, UI = { CONSTANTS = {} }, SettingsComponents = controls }
local theme = "blizzard"
function BFL:GetModule(key) return modules[key] end
function BFL:RegisterModule(key, value) modules[key] = value return value end
function BFL:RegisterLocale(_, load) load() end
function BFL:IsSecret(value) return value == "restricted" end
function BFL:GetEffectiveTheme() return theme end
function BFL:GetElvUIEngine() return { media = { backdropcolor = { 0.6, 0.1, 0.2, 1 } } } end
function DB:Get(key, fallback)
	if values[key] ~= nil then return values[key] end
	return fallback
end
function DB:Set(key, value) values[key] = value end
function notifications:Clear() self:HideToast() end
function notifications:Dismiss() self:HideToast() end
function notifications:OnQuickJoinClick() clicks = clicks + 1 end
local function loadModule(path)
	return assert(loadfile(root .. "/" .. path, "t", env))("BetterFriendlist", BFL)
end
loadModule("Locales/enUS.lua")
env.SlashCmdList = {}
loadModule("Utils/ClassicCompat.lua")
loadModule("Data/ClassColors.lua")
loadModule("Utils/ClassUtils.lua")
env.RAID_CLASS_COLORS = { MAGE = { r = 63 / 255, g = 199 / 255, b = 235 / 255, colorStr = "ff3fc7eb" } }
local mage = "|cff3fc7ebSelya|r"
loadModule("Utils/FontManager.lua")
function BFL.FontManager:GetOrCreateFontFamily(path, size, flags)
	return { path = path, size = size, flags = flags }
end
loadModule("Modules/NotificationToast.lua")
check(allocated == 0, "renderer allocated UI before use")
local sample = notifications:CreateToastSample(env.UIParent)
local function preview(event) return notifications:UpdateToastSample(sample, event) end
local width, height, scale = preview(true)
local function checkCorner(frame, offset)
	local point = frame.testClose.point
	check(point[1] == "TOPRIGHT" and point[2] == offset and point[3] == offset, "close button not flush with edge")
end
checkCorner(sample, 0)
values.toastBorder = "thin"
preview(true)
checkCorner(sample, 0)
values.toastBorder = nil
preview(true)
checkCorner(sample, 0)
local function checkSwatch(key, expected, quickJoin)
	local r, g, b = notifications:GetToastSwatch(key, quickJoin)
	check(r == expected[1] and g == expected[2] and b == expected[3], "mismatched " .. key .. " in " .. theme)
end
checkSwatch("background", sample.bg)
check(select(4, notifications:GetToastSwatch("background")) == sample.backdrop.bgFile, "missing stock background texture")
checkSwatch("border", sample.edge)
checkSwatch("online", sample.stripe.color)
checkSwatch("line1", sample.title.color)
checkSwatch("line2", sample.detail.color)
local summary = widget()
values.toastFontFlags1, values.toastSize1, values.toastFontShadow = "THICKOUTLINE", 28, true
values.toastColors = { line1 = { r = 0.1, g = 0.7, b = 0.8 } }
values.toastHeight = 30
preview(true)
local size = notifications:StyleToastLineSummary(summary, 1, false)
check(size == 28 and summary.font.size == 28 and sample.title.font.size < 28, "header inherited card shrinkage")
check(summary.font.flags == "THICKOUTLINE" and summary.font.path == sample.title.font.path
	and summary.shadow[2] == -1 and summary.color[2] == 0.7, "header lost explicit typography")
values.toastQuickJoinSize1, values.toastQuickJoinFontFlags1 = 9, "OUTLINE"
notifications:StyleToastLineSummary(summary, 1, true)
check(summary.font.size == 9 and summary.font.flags == "OUTLINE" and summary.shadow[2] == 0
	and summary.color[2] == 0.82, "header retained settings from the other tab")
values = {}
preview(true)
check(width == 340 and height == 80 and scale == 1, "default dimensions")
check(sample.title.text == "Mira is online" and sample.detail.text == mage .. "  ·  World of Warcraft", "default content")
check(sample.title.font.flags == "SLUG" and sample.detail.font.flags == "SLUG", "default line flags")
check(not sample.scripts.OnUpdate and not sample.scripts.OnClick and not sample.shown, "sample got live behavior")
check(not env.BetterFriendlistNotificationToast and sounds == 0, "passive sample started real toast")
check(sample.backdrop.edgeFile:find("Tooltip") and sample.backdrop.bgFile:find("DialogBox"), "stock card")
local original = sample.backdrop
preview(false)
check(sample.backdrop == original and sample.detail.text == "" and not sample.detail.shown, "stale detail or backdrop")
checkSwatch("offline", sample.stripe.color)
values.toastStyle = "blizzard"
preview(true)
check(sample.backdrop.edgeFile == "native-edge" and sample.title.text == "Mira"
	and sample.status.text == "Online" and not sample.stripe.shown, "Blizzard layout")
checkSwatch("background", sample.bg)
checkSwatch("border", sample.edge)
checkSwatch("line3", sample.status.color)
values.toastStyle = "bfl"
-- Exercise real popup opacity and color tokens without the Mainline-only
-- FriendsUI module, including a profile override and a return to the preset.
loadModule("Data/SkinColors.lua")
local palette = loadModule("Modules/ThemePalette.lua")
modules.SkinEngine = { colors = {} }
theme = "dark"
palette:ApplyToColors(modules.SkinEngine.colors, BFL.DefaultSkinColors)
preview(true)
check(sample.bg[4] == 0.78 and sample.edge[4] == 0.82, "Dark popup and border opacity")
checkSwatch("background", sample.bg)
checkSwatch("border", sample.edge)
theme = "custom"
values.customTheme = { surfaceColor = { r = 0.13, g = 0.24, b = 0.35, a = 1 },
	borderColor = { r = 0.8, g = 0.6, b = 0.4, a = 1 } }
palette:ApplyToColors(modules.SkinEngine.colors, BFL.DefaultSkinColors)
preview(true)
check(sample.bg[1] == 0.13 and sample.bg[4] == 0.78 and sample.edge[3] == 0.4, "Custom popup tokens")
checkSwatch("background", sample.bg)
checkSwatch("border", sample.edge)
values.toastColors = { background = { r = 0.42, g = 0, b = 0 } }
preview(true)
check(sample.bg[1] == 0.42, "toast override did not take priority")
checkSwatch("background", sample.bg)
values.toastColors = {}
preview(true)
check(sample.bg[1] == 0.13, "toast reset did not restore the custom theme")
for i, key in ipairs({ "atrocity", "msuf" }) do
	theme = key
	modules.SkinEngine = { colors = { popup = { i / 10, 0.1, 0, 0.75 }, accent = { 0.2, i / 10, 1 } } }
	preview(true)
	check(sample.bg[1] == i / 10 and sample.bg[4] == 0.75 and sample.title.color[2] == i / 10, key)
	checkSwatch("background", sample.bg)
	checkSwatch("line1", sample.title.color)
	preview("quickJoin")
	checkSwatch("online", sample.stripe.color, true)
end
theme = "elvui"
preview(true)
check(sample.bg[1] == 0.6 and sample.backdrop.edgeSize == 1, "ElvUI media")
checkSwatch("background", sample.bg)
theme = "ellesmereui"
modules.EllesmereUISkin = { GetPalette = function() return { control = { 0.7, 0, 0, 0.95 } } end }
preview(true)
check(sample.bg[1] == 0.7, "EllesmereUI panel")
checkSwatch("background", sample.bg)
theme = "blizzard"
values = {
	toastLine1 = "character", toastLine2 = "game", toastLine3 = "status", toastShowIcon = false,
	toastWidth = 100, toastHeight = 24, toastScale = 180, toastSize1 = 8, toastSize2 = 8, toastSize3 = 28,
	toastBorder = "thick", toastBackground = "solid", toastOpacity = 40, toastFontShadow = true,
	toastColors = { background = { r = 0.1, g = 0, b = 0 }, border = { r = 0, g = 0.3, b = 0 },
		online = { r = 0.2, g = 0, b = 0 }, offline = { r = 0.4, g = 0, b = 0 } },
}
width, height, scale = preview(true)
check(width == 220 and height == 40 and scale == 1.5, "dimension limits")
check(sample.title.text == mage and sample.detail.text == "World of Warcraft" and sample.status.text == "Online",
	"custom ordering")
check(not sample.icon.shown and sample.title.point[2] < 25 and sample.title.shadow[2] == -1, "icon or shadow")
check(sample.backdrop.edgeSize == 3 and sample.bg[1] == 0.1 and sample.bg[4] == 0.4 and sample.edge[2] == 0.3,
	"custom surface")
check(sample.stripe.color[1] == 0.2, "online accent")
checkSwatch("online", sample.stripe.color)
checkSwatch("border", sample.edge)
checkSwatch("background", sample.bg)
for _, line in ipairs(sample.lines) do
	check(line.font.size >= 8 and -line.point[3] + line.font.size < height - 3, "minimum height clipping")
	check(line.wrap == false and line.maxLines == 1 and line.width + line.point[2] < width - 22, "close button overlap")
end
preview(false)
check(not sample.title.shown and not sample.detail.shown and sample.status.shown, "collapse empty rows")
check(sample.stripe.color[1] == 0.4 and -sample.status.point[3] < 20, "offline centering")
checkSwatch("offline", sample.stripe.color)
values.toastBorder, values.toastBackground = "none", "none"
values.toastLine1, values.toastLine2, values.toastLine3 = "none", "none", "none"
preview(true)
check(sample.bg[4] == 0 and sample.edge[4] == 0 and not sample.title.shown and sample.icon.shown, "invisible notification")
values.toastShowIcon = true
preview(true)
check(sample.icon.shown and not sample.title.shown and not sample.detail.shown and not sample.status.shown, "icon only")

values = { toastSoundOnline = "default", toastLine1 = "name", toastLine2 = "character", toastLine3 = "game",
	toastFontFlags1 = "OUTLINE,MONOCHROME", toastColors = { line1 = { r = 0.3, g = 0, b = 0 } } }
notifications:ShowToast(true, "|cffeeee00Mira|r", "restricted", true, { character = "restricted", game = "restricted" })
local live, frames = env.BetterFriendlistNotificationToast, allocated
checkCorner(live, 0)
check(live.title.text == "Mira" and live.title.color[1] == 0.3 and live.title.font.flags == "OUTLINE,MONOCHROME",
	"font flags and name color override")
check(live.detail.text == "" and live.status.text == "" and sounds == 1, "restricted fields")
preview(false)
check(live.shown and live.title.text == "Mira" and sounds == 1, "sample interfered with real toast")
values.toastLine1 = "fmt:%name% |red| |cffff0000R|r |cnNORMAL_FONT_COLOR:G|r"
notifications:ShowToast(false, "|cffeeee00Mi|r|cnNORMAL_FONT_COLOR:ra|r", "", false)
check(live.title.text == "Mira ||red|| ||cffff0000R||r ||cnNORMAL_FONT_COLOR:G||r",
	"line color override damaged literal pipes: " .. live.title.text)
do
	local fields = { character = "Selya", clientProgram = "WoW", classFile = "MAGE", game = "Selya Town", activity = "Selya" }
	local function show(detail, online)
		notifications:ShowToast(online ~= false, "Selya", detail, false, fields)
	end
	values = { toastLine1 = "fmt:%name% (%character%)", toastLine2 = "fmt:%default% / %detail%",
		toastLine3 = "fmt:%game% · %activity%" }
	show("Selya · Selya Town")
	check(live.title.text == "Selya (" .. mage .. ")" and live.status.text == "Selya Town · Selya"
		and live.detail.text == mage .. " · Selya Town / " .. mage .. " · Selya Town", "color only character spans")
	show("Selya Town")
	check(live.detail.text == "Selya Town / Selya Town", "character prefix colored the game name")
	values.toastColors = { line1 = { r = 0.1, g = 0.2, b = 0.3 } }
	show("Selya")
	check(live.title.text == "Selya (Selya)" and live.title.color[1] == 0.1 and live.detail.text == mage .. " / " .. mage,
		"manual color should override exactly its own line")
	values = { toastLine1 = "character", toastLine2 = "detail" }
	values.colorClassNames = false
	show("Selya")
	check(live.title.text == "Selya" and live.detail.text == "Selya", "disabled class colors")
	values.colorClassNames = true
	for _, case in ipairs({
		{ "Fen", "MAGE" }, { "restricted", "MAGE" }, { "WoW", "MAGE", false },
		{ "WoW", "restricted" }, { "WoW", "UNKNOWN" }, { "WoW" },
	}) do
		fields.clientProgram, fields.classFile = case[1], case[2]
		show("Selya", case[3])
		check(live.title.text == "Selya" and live.detail.text == "Selya", "unexpected WoW color for " .. case[1])
	end
	fields.classFile = "EVOKER"
	show("Selya")
	check(live.title.text == "|cff33937fSelya|r", "cross-client class color fallback")
end
for _, case in ipairs({
	{ "%name%:", "Mira:" },
	{ "%name% - %game% - %status%", "Mira - Offline" },
	{ "%game% · %name% [%character%] / %detail%", "Mira" },
	{ "[] %name% ()", "[] Mira ()" },
}) do
	values.toastLine1 = "fmt:" .. case[1]
	preview(false)
	check(sample.title.text == case[2], case[1] .. " rendered as " .. sample.title.text)
end
values = { toastSoundQuickJoin = "default", toastLine1 = "none", toastLine2 = "character", toastLine3 = "fmt:%game%" }
check(notifications:GetToastLineFormat(1, true) == "%default%" and notifications:GetToastLineFormat(1) == "",
	"Quick Join format inherited hidden presence line")
notifications:PreviewQuickJoin()
live.scripts.OnClick(live)
check(live.title.text == "Mira" and live.detail.text == "Dungeon" and live.status.text == "Dungeon Finder · Tank, Healer"
	and sounds == 2 and clicks == 0, "Quick Join sample defaults and test sound")
values.toastQuickJoinLine1, values.toastQuickJoinLine2, values.toastQuickJoinLine3 =
	"fmt:%status% - %NAME%", "none", "fmt:%activity% [%queue%] / %roles%"
check(notifications:GetToastLineFormat(1, true) == "%status% - %NAME%" and notifications:GetToastLineFormat(2, true) == "",
	"Quick Join custom format or empty line")
preview("quickJoin")
check(sample.title.text == "Quick Join - Mira" and not sample.detail.shown
	and sample.status.text == "Dungeon [Dungeon Finder] / Tank, Healer", "custom Quick Join fields")
preview(true)
check(not sample.title.shown and sample.detail.text == mage and sample.status.text == "World of Warcraft",
	"Quick Join format leaked into presence")
values.toastQuickJoinLine1, values.toastQuickJoinLine2, values.toastQuickJoinLine3 =
	"fmt:%default% (%game%)", "fmt:%default% [%character%]", "fmt:%default%"
for _, case in ipairs({
	{ "PvP", "restricted", "PvP" }, { "restricted", "Tank", "Tank" },
	{ "restricted", "restricted", "" }, { "PvP", "Tank", "PvP · Tank" },
}) do
	notifications:ShowToast(true, "Aster", "Dungeon", false, {
		quickJoin = true, activity = "Dungeon", queue = case[1], roles = case[2], character = "Hidden", game = "Hidden",
	})
	check(live.title.text == "Aster" and live.detail.text == "Dungeon" and live.status.text == case[3]
		and live.status.shown == (case[3] ~= ""), "restricted Quick Join fields or dangling punctuation")
end
values = { toastSoundOffline = "default", toastSoundQuickJoin = "default" }
notifications:ShowToast(true, "Aster", "Dungeon", true, { quickJoin = true, activity = "Dungeon" })
live.scripts.OnClick(live)
notifications:Preview(false)
live.scripts.OnClick(live)
check(sounds == 4 and clicks == 1 and not live.quickJoin, "stale group click or missing test sound")
notifications:HideToast()
check(not live.shown and live.title.text == "" and live.detail.text == "" and live.status.text == "", "stale text")
check(allocated == frames, "repeated paints allocated frames")
do
	local fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\title-icon-battlenet"
	local requests, cleared, legacy = {}, 0, 0
	BFL.IsMainline = true
	env.Enum = { TitleIconVersion = { Medium = 1, Small = 0 } }
	local result = -141290
	local textureAPI = {
		SetTitleIconTexture = function(icon, client, version, ...)
			requests[#requests + 1] = {
				client = client, version = version, extra = select("#", ...), subIcon = ...,
			}
			check(not icon.bound and icon.texture == nil, "reused a previous title binding")
			if result == "error" then error("missing product") end
			icon.bound = client
			if result then icon:SetTexture(result) end
		end,
		ClearTitleIconTexture = function(icon)
			cleared = cleared + 1
			icon.bound = nil
			icon:SetTexture(nil)
		end,
		GetTitleIconTexture = function() legacy = legacy + 1 end,
		GetAtlasInfo = function() legacy = legacy + 1 end,
	}
	env["C_" .. "Texture"] = textureAPI
	values = { toastLine1 = "fmt:%name% [%activity%]", toastSoundOnline = "off" }
	local game = { clientProgram = "WoW", subIcon = "forever", activity = "In town" }
	local function show(fields) notifications:ShowToast(true, "Mira", "", false, fields or game) end
	show()
	check(live.title.text == "Mira [In town]" and requests[1] and requests[1].client == "WoW"
		and requests[1].subIcon == "forever" and requests[1].version == 1
		and live.icon.texture == -141290 and not live.icon.desaturated, "toast must use the Modern title setter")
	notifications:ShowToast(false, "Mira", "", false, game)
	check(#requests == 1 and live.title.text == "Mira" and live.icon.texture == fallback
		and live.icon.coords[2] == 1 and live.icon.desaturated and not live.icon.bound, "offline retains game data")
	show()
	notifications:ShowToast(true, "Mira", "", false, { quickJoin = true, activity = "Dungeon" })
	check(#requests == 2 and live.icon.texture == 525134 and live.icon.coords[2] == 0.94 and not live.icon.bound,
		"Quick Join retained the game binding")
	show()
	values.toastShowIcon = false
	show()
	check(#requests == 3 and not live.icon.shown and not live.icon.texture and not live.icon.bound, "hidden icon still bound")
	values.toastShowIcon = true
	show()
	notifications:Clear()
	check(not live.shown and not live.icon.texture and not live.icon.bound and cleared == 4,
		"closing a toast must clear its native binding")
	for _, fields in ipairs({ {}, { clientProgram = "" }, { clientProgram = "restricted" } }) do
		show(fields)
		check(#requests == 4 and live.icon.texture == fallback, "masked or unreadable product requested an icon")
	end
	notifications:Preview(true)
	preview(true)
	check(requests[5].client == "WoW" and requests[6].client == "WoW"
		and live.title.text == "Mira [" .. BFL.L.SETTINGS_LEGACY_SAMPLE_ZONE .. "]"
		and sample.title.text == live.title.text, "test and passive sample differ")
	preview(false)
	check(not sample.icon.bound and sample.icon.texture == fallback and live.icon.texture == result,
		"sample and live requests conflicted")
	BFL.IsMainline, BFL.IsClassic = false, true
	show()
	check(requests[#requests].extra == 0 and live.icon.texture == result, "Classic received a sub-icon argument")
	BFL.IsMainline, BFL.IsClassic = true, false
	show({ clientProgram = "Pro", subIcon = "restricted", activity = "restricted" })
	check(live.title.text == "Mira" and not requests[#requests].subIcon, "restricted sub-icon or activity")
	local media = { Pro = "overwatch", Fen = "diablo4", D3 = "diablo3", S2 = "starcraft", WoW = "wow", Hero = "heroes" }
	local function visibleIcon(frame)
		return frame.iconReserve and frame.iconReserve.shown and frame.iconReserve or frame.icon
	end
	for _, case in ipairs({ { "Pro", false }, { "GRY", -141264 }, { "Fen", 0 }, { "Hero", "error" },
		{ "S2", false }, { "D3", false }, { "WoW", -141290 }, { "WTCG", -141270 }, { "Pro", -145678 } }) do
		result = case[2]
		local before = #requests
		show({ clientProgram = case[1] })
		local want = type(result) == "number" and result ~= 0 and result
			or fallback:gsub("battlenet$", media[case[1]] or "battlenet")
		local visible = visibleIcon(live)
		check(#requests == before + 1 and requests[#requests].client == case[1] and requests[#requests].version == 1
			and visible.texture == want and visible.coords[2] == 1 and visible.coords[3] == 0,
			"Modern title or matching bundled artwork for " .. case[1])
	end
	result = false
	show({ clientProgram = "Pro" })
	local reserve = live.iconReserve
	check(reserve and reserve.shown and not live.icon.texture and live.icon.bound == "Pro",
		"pending Modern texture was overwritten by a fallback")
	live.icon:SetTexture(-142222)
	live.scripts.OnUpdate(live, 0.2)
	check(not reserve.shown and live.icon.texture == -142222 and live.icon.bound == "Pro", "late title not promoted")
	show({ clientProgram = "Hero" })
	check(live.iconReserve == reserve and reserve.shown and reserve.texture == fallback:gsub("battlenet$", "heroes")
		and not live.icon.texture and live.icon.bound == "Hero", "Heroes reserve replaced the pending native icon")
	live.icon:SetTexture(-142223)
	live.scripts.OnUpdate(live, 0.2)
	check(not reserve.shown and live.icon.texture == -142223, "late Heroes title did not replace its reserve")
	show({ clientProgram = "UnknownProduct" })
	check(live.iconReserve == reserve and reserve.shown and reserve.texture == fallback and not live.icon.texture,
		"unbundled product needs a separate Battle.net logo")
	notifications:ShowToast(true, "Mira", "", false, { quickJoin = true })
	check(not reserve.shown and not live.icon.bound and live.icon.texture == 525134, "Quick Join retained reserve")
	show({ clientProgram = "S2" })
	notifications:HideToast()
	check(not reserve.shown and not live.icon.bound, "hidden toast left reserve active")
	preview(true)
	check(visibleIcon(sample).texture:match("title%-icon%-wow$") and not sample.icon.texture, "sample reserve")
	sample.icon:SetTexture(-141290)
	sample.scripts.OnUpdate(sample, 0.2)
	check(not sample.iconReserve.shown and not sample.scripts.OnUpdate, "passive sample should stop checking once loaded")
	preview(true)
	preview(false)
	check(not sample.iconReserve.shown and not sample.scripts.OnUpdate and sample.icon.texture == fallback,
		"offline sample retained pending title")
	env["C_" .. "Texture"] = { ClearTitleIconTexture = textureAPI.ClearTitleIconTexture }
	show()
	check(live.icon.texture:match("title%-icon%-wow$") and not live.icon.bound and legacy == 0, "missing setter or legacy icon path")
	BFL.IsMainline, BFL.IsClassic, env.Enum, env["C_" .. "Texture"] = nil, nil, nil, nil
	notifications:Clear()
	check(allocated == frames and sounds == 4, "icon resolution created UI or played sounds")
end
values = { toastWidth = 220, toastHeight = 56, toastScale = 150 }
values.toastPosition, values.toastX, values.toastY = "custom", 0.8, 0.2
local bottom = 0
function live:GetBottom() return bottom end
function live:GetCenter() return 320, 240 end
local refreshed = 0
local function editPosition()
	notifications:Preview(true, function() refreshed = refreshed + 1 end)
end
local function click(label)
	local button = placementButtons[label]
	button.scripts.OnClick(button)
end
editPosition()
check(live.width == 220 and live.height == 56 and live.scale == 1.5, "editor moved or resized the actual toast")
check(live.controls.point[1] == "BOTTOM" and live.controls.point[3] == "TOP", "placement controls cover bottom edge")
live.scripts.OnDragStart(live)
bottom = 300
live.scripts.OnDragStop(live)
check(live.controls.point[1] == "TOP" and live.controls.point[3] == "BOTTOM", "controls remain above after dragging")
click(env.RESET)
check(live.point[1] == "BOTTOMLEFT" and values.toastPosition == "custom", "reset should preview chat until applied")
click(env.APPLY)
check(values.toastPosition == "chat" and values.toastX == 0.8 and values.toastY == 0.2 and refreshed == 1,
	"applying reset should follow chat and preserve the previous custom coordinates")
editPosition()
click(env.RESET)
live.scripts.OnDragStart(live)
live.scripts.OnDragStop(live)
click(env.APPLY)
check(values.toastPosition == "custom" and values.toastX == 0.375 and values.toastY == 0.5 and refreshed == 2,
	"drag after reset should save the scaled custom position")
editPosition()
click(env.RESET)
click(env.CANCEL)
check(not live.shown and values.toastPosition == "custom" and values.toastX == 0.375 and values.toastY == 0.5
	and refreshed == 2, "cancel after reset changed the saved position")
editPosition()
click(env.APPLY)
check(values.toastPosition == "custom" and refreshed == 3, "canceled reset leaked into next edit")
values = {}

-- Build only the real notifications section of the shared General page.
loadModule("Modules/Settings.lua")
modules.Settings.internals.GetAccentColor = function(...) return ... end
loadModule("BetterFriendlist_Settings/Modules/SettingsTabs.lua")
loadModule("BetterFriendlist_Settings/Modules/GeneralSettingsTab.lua")
local append
for index = 1, 40 do
	local key, value = debug.getupvalue(modules.Settings.RefreshGeneralTab, index)
	if key == "AppendNotifications" then append = value break end
end
local quickJoin, applied = false, nil
function notifications:CanSelect(key)
	if key == "toastQuickJoin" then
		assert(BFL.IsMainline, "Classic queried Quick Join readiness")
		return quickJoin
	end
	return key ~= "toastOffline"
end
function notifications:ApplySettings(key) applied = key end
function controls:CreateSlider(_, label, low, high, _, _, change) return { label = label, change = change } end
function BFL.IsModernDropdown(dropdown) return dropdown.modern end
function BFL.SetDropdownText(dropdown, text) dropdown.text = text end
function controls:CreateDropdown(_, label, choices, selected, change)
	local button = { enabled = true, modern = BFL.IsMainline }
	function button:SetEnabled(value) self.enabled = value end
	return { label = label, change = change, choices = choices, selected = selected,
		SetAlpha = noop, DropDown = button.modern and button or { Button = button } }
end
function controls:CreateInput(_, label, initial, change)
	local box = widget()
	function box:SetNumeric(on) self.numeric = on end
	box:SetText(initial)
	return { label = label, Input = box, change = function(text) change(text, box) end, BFL_SearchLabels = { label },
		SetValue = function(_, text) box:SetText(text) end }
end
function controls:CreateColorPicker(_, label, _, _, opts) return { label = label, opts = opts, SetColor = noop } end
function controls:CreateCheckbox(_, opts) return { label = opts.label, change = opts.callback } end
function controls:CreateButton(_, label) return { label = label } end
modules.LegacySettingsStyle = { SkinActions = function(_, tabs)
	check(tabs[1].isTopTab and tabs[2].isTopTab and tabs[1].selected ~= tabs[2].selected, "native tab skin state")
end }
function controls:CreateHeader(_, label) return { label = label } end
function controls:CreateSpacer() return {} end
local function build()
	local rows, byLabel = {}, {}
	append({}, rows, DB)
	for index, row in ipairs(rows) do
		row.order = index
		if row.label then byLabel[row.label] = row end
		for _, label in ipairs(row.BFL_SearchLabels or {}) do byLabel[label] = row end
	end
	return byLabel
end
local L = BFL.L
BFL.IsMainline = true
values.toastQuickJoin = "blizzard"
local waiting = build()
local switch = assert(waiting[L.NOTIF_FORMAT_SWITCH], "missing Quick Join tab")
local presence, group = switch.tabs[1], switch.tabs[2]
check(presence.selected and not group.selected and presence:GetWidth() == group:GetWidth(), "active presence tab")
check(switch.minTabWidth == presence:GetWidth() and switch.tabPadding == 12, "native OnShow resize contract")
check(switch.order < waiting[L.NOTIF_ONLINE].order and not waiting[L.TAB_QUICK_JOIN]
	and waiting[L.NOTIF_LINE3].order == waiting[L.NOTIF_LINE1].order + 4
	and waiting[L.NOTIF_LINE3].order < waiting[L.NOTIF_FONTS].order
	and waiting[L.NOTIF_FONTS].order < waiting[L.SETTINGS_FONT_SHADOW].order
	and waiting[L.NOTIF_FONTS].order < waiting[L.NOTIF_FLAGS1].order, "incorrect tab or typography placement")
modules.LegacySettingsReview = { Navigate = function(_, route, hit)
	check(route == "notifications", "switched to wrong route")
	modules.Settings.editingQuickJoinLines = hit.toastQuickJoin
	waiting = build()
end }
local function changeTab(index)
	waiting[L.NOTIF_FORMAT_SWITCH].tabs[index]:Click()
	check(waiting[L.NOTIF_FORMAT_SWITCH].tabs[index].selected, "selected tab after rebuild")
end
local original = notifications:GetToastLineFormat(1)
for i = 1, 3 do
	local option = waiting[L["NOTIF_WRAP" .. i]]
	check(option.order == waiting[L["NOTIF_LINE" .. i]].order + 1, "wrap belongs to its line")
	option.change(i == 1)
end
check(not waiting[L.NOTIF_OFFLINE].choices.isOptionEnabled("bfl"), "unsafe presence switch enabled")
changeTab(2)
local selector = waiting[L.TAB_QUICK_JOIN]
waiting[L.NOTIF_WRAP2].change(true)
check(values.toastWrap1 and not values.toastWrap2 and not values.toastQuickJoinWrap1 and values.toastQuickJoinWrap2,
	"notification wrap choices crossed tabs")
waiting[L.NOTIF_WRAP2].change(false)
values.toastWrap1 = false
check(selector and not selector.BFL_SettingDisabled and not waiting[L.NOTIF_ONLINE], "Quick Join blocked or mixed controls")
local help = selector.BFL_SettingDescriptions[1]
check(help:find(L.NOTIF_QUICK_JOIN_HELP, 1, true) and help:find(L.NOTIF_QUICK_JOIN_UNAVAILABLE, 1, true),
	"Quick Join missing temporary availability help")
local groupFields = modules.Settings:GetFormatFields("toast")
check(waiting[L.NOTIF_LINE3].BFL_SettingDescriptions[1]:find("%queue% · %roles%", 1, true)
	and groupFields[4].token == "%queue%" and groupFields[5].token == "%roles%", "Quick Join fields and help")
waiting[L.NOTIF_LINE1].change("%activity%")
waiting[L.NOTIF_LINE3].change("")
check(values.toastQuickJoinLine1 == "fmt:%activity%" and values.toastQuickJoinLine3 == "none"
	and notifications:GetToastLineFormat(1) == original, "format leaked into presence")
changeTab(1)
check(waiting[L.NOTIF_LINE1].Input.text == original and modules.Settings:GetFormatFields("toast")[4].token == "%character%",
	"presence line formats and fields not restored")
changeTab(2)
check(waiting[L.NOTIF_LINE1].Input.text == "%activity%" and waiting[L.NOTIF_LINE3].Input.text == "", "group editor lost changes")
waiting[L.NOTIF_LINE1].change("%default%")
waiting[L.NOTIF_LINE3].change("%default%")
for _, choice in ipairs({ "bfl", "off", "blizzard" }) do
	check(not selector.choices.isOptionEnabled or selector.choices.isOptionEnabled(choice), "blocked Quick Join " .. choice)
	applied = nil
	selector.change(choice)
	check(values.toastQuickJoin == choice and applied == "toastQuickJoin" and build()[L.TAB_QUICK_JOIN].selected(choice),
		"Quick Join preference lost while native delivery is unavailable")
end
BFL.IsForever = true
check(build()[L.TAB_QUICK_JOIN], "Forever hides Quick Join when unavailable")
quickJoin = true
local groupRows = build()
check(groupRows[L.TAB_QUICK_JOIN] and not groupRows[L.NOTIF_TEST_QUICK_JOIN], "Quick Join selector or duplicate test action")
check(groupRows[L.TAB_QUICK_JOIN].BFL_SettingDescriptions[1] == L.NOTIF_QUICK_JOIN_HELP, "stale availability help")
BFL.IsMainline, BFL.IsForever, BFL.IsClassic = false, false, true
local classicCard = notifications:CreateToastSample(env.UIParent)
notifications:UpdateToastSample(classicCard, true)
checkCorner(classicCard, 2)
local savedBorder = values.toastBorder
values.toastBorder = "thin"
notifications:UpdateToastSample(classicCard, true)
checkCorner(classicCard, 3)
values.toastBorder = savedBorder
local classic = build()
check(not classic[L.TAB_QUICK_JOIN] and not classic[L.NOTIF_FORMAT_SWITCH] and classic[L.NOTIF_FONTS]
	and not classic[L.NOTIF_LINE2].BFL_SettingDescriptions[1]:find(L.TAB_QUICK_JOIN, 1, true),
	"Classic exposed Quick Join")
BFL.IsMainline, BFL.IsClassic = true, false
changeTab(1)
local rows = waiting
check(not rows[L.SETTINGS_FONT_FLAGS], "global toast flags dropdown still present")
check(rows[L.NOTIF_BORDER_COLOR].opts.automaticColor() == notifications:GetToastSwatch("border", false),
	"presence picker did not resolve its current border color")
for index = 1, 3 do
	local label = L["NOTIF_FLAGS" .. index]
	check(rows[label].selected("SLUG") and classic[label].selected("SLUG"), "missing default flags for line " .. index)
end
rows[L.NOTIF_FLAGS1].change("THICKOUTLINE")
rows[L.NOTIF_FLAGS2].change("NONE")
rows[L.NOTIF_FLAGS3].change("MONOCHROME")
check(values.toastFontFlags1 == "THICKOUTLINE,SLUG" and values.toastFontFlags2 == ""
	and values.toastFontFlags3 == "MONOCHROME,SLUG", "independent flag selections")
local reopened = build()
check(reopened[L.NOTIF_FLAGS1].selected("THICKOUTLINE") and reopened[L.NOTIF_FLAGS2].selected("NONE")
	and reopened[L.NOTIF_FLAGS3].selected("MONOCHROME"), "line flags lost on reopening Settings")
values.toastStyle = "blizzard"
preview(true)
check(sample.title.font.flags == "THICKOUTLINE,SLUG" and sample.detail.font.flags == ""
	and sample.status.font.flags == "MONOCHROME,SLUG", "presence line flags")
values.toastStyle = nil
rows[L.NOTIF_FLAGS3].change("SLUG")
groupRows[L.NOTIF_FLAGS2].change("OUTLINE")
groupRows[L.NOTIF_WIDTH].change("440")
groupRows[L.NOTIF_HEIGHT].change("92")
groupRows[L.NOTIF_SCALE].change(120)
groupRows[L.NOTIF_DURATION].change(11)
groupRows[L.BROKER_SETTINGS_SHOW_ICON].change(false)
groupRows[L.NOTIF_OPACITY].change(45)
groupRows[L.NOTIF_QUICK_JOIN_COLOR].opts.captureCallbacks(1, 1, 1)(0.23, 0.4, 0.6)
check(groupRows[L.NOTIF_QUICK_JOIN_COLOR].opts.automaticColor() == 0.23,
	"Quick Join picker used presence colors")
local qw, qh, qs = preview("quickJoin")
check(qw == 440 and qh == 92 and qs == 1.2 and not sample.icon.shown and sample.stripe.color[1] == 0.23
	and values.toastQuickJoinDuration == 11 and values.toastQuickJoinOpacity == 45, "group frame overrides")
check(sample.title.font.flags == "SLUG" and sample.detail.font.flags == "OUTLINE,SLUG"
	and sample.status.font.flags == "SLUG", "Quick Join flags leaked")
check(not groupRows[L.NOTIF_ON_COLOR] and not rows[L.NOTIF_QUICK_JOIN_COLOR]
	and not values.toastDuration and not values.toastOpacity and not values.toastShowIcon, "leaked group settings")
local widthRow, heightRow = rows[L.NOTIF_WIDTH], rows[L.NOTIF_HEIGHT]
check(widthRow.Input.numeric and heightRow.Input.numeric, "size must use numeric inputs")
widthRow.change("1024")
heightRow.change("5")
check(values.toastWidth == 600 and values.toastHeight == 24 and heightRow.Input.text == "24", "clamp size")
heightRow.change("32")
heightRow.change("")
check(values.toastHeight == 32 and heightRow.Input.text == "32", "empty size keeps previous value")
widthRow.change("381")
rows[L.NOTIF_LINE3].change("%game%")
rows[L.SETTINGS_FONT_SHADOW].change(true)
check(values.toastWidth == 381 and rows[L.NOTIF_LINE3].Input.text == "%game%" and values.toastFontShadow, "Settings callbacks")
rows[L.NOTIF_LINE1].change("%NAME% (%character%)")
rows[L.NOTIF_LINE2].change("")
preview(true)
check(sample.title.text == "Mira (" .. mage .. ")" and not sample.detail.shown and sample.status.text == "World of Warcraft",
	"combined format or hidden line")
preview(false)
check(sample.title.text == "Mira" and not sample.status.shown, "offline empty token left dangling brackets")
rows[L.NOTIF_LINE1].change("%default%")
rows[L.NOTIF_LINE3].change("%activity%")
preview(true)
check(sample.status.text == L.SETTINGS_LEGACY_SAMPLE_ZONE, "presence activity missing from Settings preview")
preview("quickJoin")
check(sample.title.text == "Mira" and sample.detail.text == "Dungeon" and sample.status.text == "Dungeon Finder · Tank, Healer",
	"presence settings changed Quick Join defaults")
values.toastHeight = 24
preview(false)
check(sample.height == 24 and values.toastHeight == 24, "compact single line")
values.toastQuickJoinHeight = 24
values.toastQuickJoinSize1, values.toastQuickJoinSize2, values.toastQuickJoinSize3 = 8, 8, 8
rows[L.NOTIF_LINE2].change("%status%")
preview("quickJoin")
check(sample.height == 40 and values.toastHeight == 24 and sample.status.font.size >= 8, "three compact lines")
do
	local saved = values
	values = { toastWidth = 220, toastHeight = 42, toastWrap2 = true, toastLine3 = "status" }
	sample.detail.naturalHeight = 60
	local _, grown = preview(true)
	check(sample.detail.wrap and not sample.title.wrap and not sample.status.wrap and grown >= 80
		and sample.detail.point[3] - sample.status.point[3] >= 60 and sample.detail.width <= 172,
		"wrapped presence line overlaps its neighbor or the close button")
	check(sample.height == grown and values.toastHeight == 42 and sample.detail.measured == 1, "stored height changed")
	local _, empty = preview(false)
	check(empty == 42 and not sample.detail.shown and sample.detail.measured == 1, "empty line reserved extra height")
	values.toastQuickJoinWrap1, values.toastQuickJoinHeight = true, 44
	sample.title.naturalHeight = 72
	local _, groupHeight = preview("quickJoin")
	check(groupHeight > 90 and sample.title.wrap and not sample.detail.wrap and sample.detail.maxLines == 1
		and sample.title.point[3] - sample.detail.point[3] >= 72, "Quick Join inherited the presence wrap layout")
	values.toastWrap2 = false
	preview(true)
	check(sample.height == 42 and not sample.title.wrap and not sample.detail.nonSpace and sample.title.maxLines == 1
		and sample.detail.measured == 1, "unwrapped sample retained wrapping or measured cropped text")
	values.toastWrap3 = true
	live.status.naturalHeight = 54
	notifications:ShowToast(true, "Mira", "Text", false, {})
	check(live.status.wrap and live.height > 70 and not live.title.wrap, "third-line wrap missing on a real toast")
	notifications:HideToast()
	values = saved
end
local media = { border = { theme = "border-path" }, background = { Wood = "wood-path", None = "" },
	sound = { None = 1, Chime = "Interface\\AddOns\\Sounds\\Chime.ogg", Bell = 45678, Empty = "", Invalid = 0 } }
local lib, soundLists = {}, 0
function lib:List(kind)
	if kind == "sound" then soundLists = soundLists + 1 return { "None", "Chime", "Bell", "Empty", "Invalid", "Missing" } end
	return kind == "border" and { "theme" } or { "None", "Wood" }
end
function lib:Fetch(kind, name, strict) assert(strict) return media[kind][name] end
env.LibStub = function(key, silent) assert(key == "LibSharedMedia-3.0" and silent) return lib end
values.toastSoundOnline, values.toastSoundOffline, values.toastSoundQuickJoin = "off", "off", "off"
local options = build()
local border, bg = options[L.SETTINGS_THEME_CUSTOM_BORDER], options[L.SETTINGS_THEME_CUSTOM_BACKGROUND]
check(#border.choices.values == 5 and border.choices.values[5] == "lsm:theme"
	and #bg.choices.values == 4 and bg.choices.values[4] == "lsm:Wood", "LSM and built-in entries")
check(border.choices.labels[5] == "theme" and bg.choices.labels[4] == "Wood", "media labels contain a prefix")
local sound, offline = options[L.NOTIF_SOUND_ONLINE], options[L.NOTIF_SOUND_OFFLINE]
check(soundLists == 1 and not options[L.NOTIF_SOUND_QUICK_JOIN] and sound.choices.values == offline.choices.values,
	"expected one shared media scan per build")
check(#sound.choices.values == 4 and sound.choices.values[1] == "default" and sound.choices.values[2] == "off"
	and sound.choices.labels[1] == L.SETTINGS_THEME_BLIZZARD and sound.choices.labels[3] == "Chime"
	and sound.choices.values[3] == "lsm:Chime" and sound.choices.values[4] == "lsm:Bell", "sound choices")
check(not sound.BFL_SettingDisabled and sound.DropDown.enabled and offline.DropDown.enabled
	and sound.choices.getSelectionText() == L.NOTIF_OFF and offline.selected("off"), "muted selectors must stay enabled")
notifications:Preview(true)
notifications:Preview(false)
notifications:PreviewQuickJoin()
check(sounds == 4 and #files == 0, "muted preview played audio")
-- The normal click callback must audition sounds even when delivery is disabled.
-- A sound choice must never display a sample or clear a live toast / placement session.
local function selectSound(row, choice, expected)
	local before, played = #files, sounds
	row.change(choice)
	check(#files == before + (expected and 1 or 0) and (not expected or files[#files] == expected)
		and sounds == played + (choice == "default" and 1 or 0), "unexpected selection audio for " .. choice)
end
values.toastOnline, values.toastOffline, values.toastQuickJoin = "off", "blizzard", "off"
notifications:Clear()
selectSound(sound, "lsm:Chime", media.sound.Chime)
check(not live.shown, "selecting a sound showed a toast")
selectSound(sound, "lsm:Chime", media.sound.Chime)
selectSound(offline, "lsm:Bell", media.sound.Bell)
check(values.toastSoundOnline == "lsm:Chime" and sound.choices.getSelectionText() == "Chime"
	and offline.choices.getSelectionText() == "Bell", "per-event sound selection")
changeTab(2)
local joinSound = waiting[L.NOTIF_SOUND_QUICK_JOIN]
check(joinSound.DropDown.enabled and joinSound.selected("off") and not waiting[L.NOTIF_SOUND_OFFLINE], "group mute or tab scope")
selectSound(joinSound, "off")
preview(true)
editPosition()
selectSound(joinSound, "default")
selectSound(joinSound, "default")
check(notifications.editing and live.controls.shown, "sound preview interrupted positioning")
selectSound(joinSound, "off")
click(env.CANCEL)
notifications:PreviewQuickJoin()
notifications:ShowToast(true, "Mira", "", true, { quickJoin = true })
check(sounds == 6 and #files == 3, "passive sample, muted event, menu rebuild or position editor played audio")
selectSound(joinSound, "lsm:Bell", media.sound.Bell)
check(live.shown and live.quickJoin, "selection dismissed or replaced a live group")
notifications:PreviewQuickJoin()
check(#files == 5 and files[5] == media.sound.Bell and sounds == 6, "group test must play the selected file once")
notifications:Preview(true)
check(#files == 6 and files[6] == media.sound.Chime and sounds == 6, "online test must play the selected file once")
notifications:ShowToast(false, "Mira", "", true)
check(#files == 7 and files[7] == media.sound.Bell and sounds == 6, "live toast must play the file ID once")
selectSound(offline, "off")
notifications:Preview(false)
check(#files == 7 and sounds == 6 and sound.selected("lsm:Chime"), "offline mute leaked or played audio")
selectSound(offline, "lsm:Bell", media.sound.Bell)
selectSound(sound, "off")
notifications:ShowToast(true, "Mira", "", true)
check(sounds == 6 and #files == 8 and sound.DropDown.enabled and offline.DropDown.enabled
	and values.toastSoundOffline == "lsm:Bell" and joinSound.selected("lsm:Bell"),
	"muting online changed another event or disabled a picker")
changeTab(1)
BFL.IsMainline, BFL.IsClassic = false, true
local muted = build()
check(muted[L.NOTIF_SOUND_ONLINE].DropDown.Button.enabled and muted[L.NOTIF_SOUND_ONLINE].selected("off")
	and not muted[L.NOTIF_SOUND_QUICK_JOIN], "Classic mute state")
selectSound(muted[L.NOTIF_SOUND_ONLINE], "default")
selectSound(muted[L.NOTIF_SOUND_ONLINE], "default")
check(muted[L.NOTIF_SOUND_ONLINE].selected("default") and muted[L.NOTIF_SOUND_OFFLINE].selected("lsm:Bell"), "Classic unmute")
BFL.IsMainline, BFL.IsClassic = true, false
check(sounds == 8 and #files == 8, "rebuilding the dropdown or checking selection played audio")
local selectionFiles = #files
local function fallback(choice, reason)
	values.toastSoundOffline = choice
	local before = sounds
	notifications:Preview(false)
	check(sounds == before + 1 and #files == selectionFiles and values.toastSoundOffline == choice, reason)
end
fallback("default", "Blizzard default")
fallback(media.sound.Chime, "raw path must never play")
fallback("lsm:Unknown", "unregistered media")
local playFile = env.PlaySoundFile
env.PlaySoundFile = function() return false end
fallback("lsm:Bell", "failed playback")
env.PlaySoundFile = function() error("unknown file") end
fallback("lsm:Bell", "invalid playback")
env.PlaySoundFile = nil
fallback("lsm:Bell", "missing playback API")
env.PlaySoundFile = playFile
border.change("lsm:theme")
bg.change("lsm:Wood")
values.toastColors = { background = { r = .3, g = .1, b = .2 } }
preview(true)
check(sample.backdrop.edgeFile == "border-path" and sample.backdrop.bgFile == "wood-path"
	and sample.bg[1] == .3, "LSM media or tint")
checkSwatch("border", sample.edge)
checkSwatch("background", sample.bg)
values.toastColors = {}
preview(true)
check(select(4, notifications:GetToastSwatch("background")) == "wood-path", "missing LSM background")
values.toastColors = { background = { r = .3, g = .1, b = .2 } }
env.LibStub = nil
fallback("lsm:Bell", "missing media pack")
check(build()[L.NOTIF_SOUND_OFFLINE].choices.getSelectionText() == L.SETTINGS_THEME_BLIZZARD, "missing media label")
preview(true)
check(sample.backdrop.edgeFile ~= "border-path" and sample.backdrop.bgFile ~= "wood-path"
	and values.toastBackground == "lsm:Wood", "unavailable LSM must keep the selection and use built-ins")
env.LibStub = function() return { List = function() error("bad media") end, Fetch = function() error("bad fetch") end } end
check(#build()[L.SETTINGS_THEME_CUSTOM_BORDER].choices.values == 4, "broken LSM broke settings")
fallback("lsm:Bell", "broken media lookup")
preview(true)
env.LibStub = function() return lib end
notifications:PreviewQuickJoin()
check(#files == selectionFiles + 1 and files[#files] == media.sound.Bell, "restored media pack")
env.LibStub = nil
local swatch = rows[L.NOTIF_COLOR1].opts
check(swatch.automaticColor() == notifications:GetToastSwatch("line1", false), "automatic line color")
local change, cancel = swatch.captureCallbacks(1, 1, 1)
change(0.1, 0.2, 0.3)
check(values.toastColors.line1.r == 0.1, "swatch change")
cancel()
check(not values.toastColors.line1, "cancel lost automatic color")
change(0.5, 0.2, 0.3)
swatch.resetCallback()
check(not values.toastColors.line1, "swatch reset")
io.write(("PASS: notification design and Settings (%d checks)\n"):format(checks))
