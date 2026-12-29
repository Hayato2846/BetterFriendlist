-- One reusable, independent window for previews, placement and live notifications.
local _, BFL = ...
local Notifications = BFL:GetModule("Notifications")
local DB = BFL:GetModule("DB")
local toast
local flat = "Interface\\Buttons\\WHITE8X8"
-- Match BetterFriendlist's appearance cards without loading the Tools companion.
local card = {
	bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
	insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local thin = { bgFile = flat, edgeFile = flat, edgeSize = 1 }
local thick = { bgFile = flat, edgeFile = flat, edgeSize = 3 }

local function Bound(value, low, high, default)
	return math.min(high, math.max(low, tonumber(value) or default))
end

local function RGBA(color, r, g, b, a)
	if type(color) ~= "table" then return r, g, b, a end
	return color[1] or color.r or r, color[2] or color.g or g, color[3] or color.b or b, color[4] or color.a or a
end

-- Resolve at paint time. Classic does not load FriendsUI, and a theme's
-- popup shell can differ from its translucent Modern content surface.
local function ToastPalette(theme)
	if theme == "elvui" then
		local engine = BFL.GetElvUIEngine and BFL:GetElvUIEngine(false)
		local media = engine and engine.media or {}
		return { background = media.backdropcolor, border = media.bordercolor, accent = media.rgbvaluecolor }
	elseif theme == "ellesmereui" then
		local skin = BFL:GetModule("EllesmereUISkin")
		if skin then return skin:GetPalette() end
	elseif theme ~= "blizzard" then
		local skin = BFL:GetModule("SkinEngine")
		if skin then return skin.colors end
	end
	local ui = BFL:GetModule("FriendsUI")
	return ui and ui:GetModernThemeColors(theme) or {}
end

local function SharedMedia()
	if not LibStub then return end
	local ok, media = pcall(LibStub, "LibSharedMedia-3.0", true)
	if ok and type(media) == "table" and type(media.Fetch) == "function" then return media end
end

local function ResolveMedia(kind, choice, media)
	if type(choice) ~= "string" or choice:sub(1, 4) ~= "lsm:" or #choice == 4 or choice:find("%c") then return end
	media = media or SharedMedia()
	if not media then return end
	local ok, path = pcall(media.Fetch, media, kind, choice:sub(5), true)
	if not ok or BFL:IsSecret(path) then return end
	-- LibSharedMedia registers file ID 1 as "None". Use the built-in Off option.
	if kind == "sound" and path == 1 then return end
	if (type(path) == "string" and path ~= "") or (type(path) == "number" and path > 0) then return path end
end

-- Store names, never file paths. Built-in styles remain available when a
-- shared media pack is missing from this installation.
function Notifications:AppendToastMedia(kind, labels, values)
	local media = SharedMedia()
	if not media or type(media.List) ~= "function" then return end
	local ok, names = pcall(media.List, media, kind)
	if not ok or type(names) ~= "table" then return end
	for _, name in ipairs(names) do
		if type(name) == "string" and not BFL:IsSecret(name) and ResolveMedia(kind, "lsm:" .. name, media) then
			labels[#labels + 1] = name
			values[#values + 1] = "lsm:" .. name
		end
	end
end

local function ToastPrefix(quickJoin)
	return quickJoin and "toastQuickJoin" or "toast"
end

-- The dropdown also uses this path without touching the live card or its queue.
function Notifications:PlayToastSound(choice)
	if choice == "off" then return end
	local file = PlaySoundFile and ResolveMedia("sound", choice)
	if file then
		local ok, played = pcall(PlaySoundFile, file)
		if ok and (BFL:IsSecret(played) or played ~= false) then return end
	end
	if PlaySound and SOUNDKIT and SOUNDKIT.UI_BNET_TOAST then PlaySound(SOUNDKIT.UI_BNET_TOAST) end
end

local function PlayEventSound(event)
	local key = event == "quickJoin" and "toastSoundQuickJoin" or (event and "toastSoundOnline" or "toastSoundOffline")
	Notifications:PlayToastSound(DB:Get(key, "off"))
end

-- Share the renderer's resolved colors with Settings. Texture-backed surfaces
-- use a tint, so also return the image for the untinted background swatch.
local function ToastStyle(theme, native)
	return native and BACKDROP_TOAST_12_12 or (theme == "blizzard" and card or thin)
end

local function BackgroundColor(theme, palette, native, colors, style, background, texture)
	local panel = theme == "ellesmereui" and palette.control or palette.popup or palette.background or palette.panel
	local image = texture or (background ~= "solid" and not colors.background and style.bgFile or flat)
	local r, g, b, a = RGBA(panel, 0.06, 0.06, 0.06, 0.94)
	if texture then
		r, g, b, a = 1, 1, 1, 1
	elseif native then
		r, g, b, a = 0, 0, 0, 0.95
	elseif image ~= flat then
		r, g, b, a = 1, 1, 1, 1
	end
	return image, RGBA(colors.background, r, g, b, background == "solid" and 1 or a)
end

local function BorderColor(theme, palette, native, colors, sharedBorder)
	local r, g, b, a = RGBA(palette.border, 0.18, 0.18, 0.18, 1)
	if sharedBorder then
		r, g, b, a = 1, 1, 1, 1
	elseif native then
		r, g, b, a = 0.55, 0.55, 0.55, 1
	elseif theme == "blizzard" then
		r, g, b, a = 0.8, 0.74, 0.62, 1
	end
	return RGBA(colors.border, r, g, b, colors.border and 1 or a)
end

local function AccentColor(palette, colors, quickJoin, online)
	local r, g, b = 0.32, 0.88, 0.49
	if quickJoin then
		r, g, b = RGBA(palette.accent, 1, 0.82, 0)
	elseif not online then
		r, g, b = 0.56, 0.58, 0.61
	end
	return RGBA(colors[(quickJoin or online) and "online" or "offline"], r, g, b, 1)
end

local function PaintSurface(frame, theme, palette, native, colors)
	local prefix = frame.settingsPrefix
	local border, background = DB:Get(prefix .. "Border"), DB:Get(prefix .. "Background")
	local sharedBorder = ResolveMedia("border", border)
	local texture = ResolveMedia("background", background)
	local style = ToastStyle(theme, native)
	local edge = style
	if border == "thick" then
		edge = thick
	elseif border == "thin" or border == "none" then
		edge = thin
	end
	local image, r, g, b, a = BackgroundColor(theme, palette, native, colors, style, background, texture)
	local edgeSize = sharedBorder and 12 or edge.edgeSize
	local insets = sharedBorder and card.insets or edge.insets
	local edgeFile = sharedBorder or edge.edgeFile
	-- BackdropTemplate compares by identity. Reuse the last combination
	-- between previews without modifying shared Blizzard backdrop tables.
	local backdrop = frame.toastBackdrop
	if not backdrop or backdrop.bgFile ~= image or backdrop.edgeFile ~= edgeFile
		or backdrop.edgeSize ~= edgeSize or backdrop.insets ~= insets then
		backdrop = {
			bgFile = image, edgeFile = edgeFile, edgeSize = edgeSize, insets = insets,
			tile = not texture and style.tile, tileSize = style.tileSize, tileEdge = edge.tileEdge,
		}
		frame.toastBackdrop = backdrop
		frame:SetBackdrop(backdrop)
		-- Mainline's RedButton-Exit aligns at the frame corner. Only the
		-- padded Classic texture needs compensation for the selected edge.
		local offset = BFL.IsClassic and (edgeFile == card.edgeFile and 2 or 3) or 0
		frame.closeButton:ClearAllPoints()
		frame.closeButton:SetPoint("TOPRIGHT", offset, offset)
	end
	local opacity = Bound(DB:Get(prefix .. "Opacity"), 0, 100, 100) / 100
	frame:SetBackdropColor(r, g, b, background == "none" and 0 or a * opacity)
	r, g, b, a = BorderColor(theme, palette, native, colors, sharedBorder)
	frame:SetBackdropBorderColor(r, g, b, border == "none" and 0 or a)
end

local function ChatPosition()
	local anchor = _G.ChatAlertFrame or _G.QuickJoinToastButton or _G.FriendsMicroButton
	if anchor and anchor:IsVisible() then
		local left, top = anchor:GetLeft(), anchor:GetTop()
		if not BFL:IsSecret(left) and not BFL:IsSecret(top) and left and top then
			local ratio = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
			return left * ratio, top * ratio + 84
		end
	end
	return 24, 280
end

local function Place(custom)
	toast:ClearAllPoints()
	local scale = toast:GetScale()
	if custom then
		local x = Bound(DB:Get(toast.settingsPrefix .. "X"), 0, 1, 0.5) * UIParent:GetWidth()
		local y = Bound(DB:Get(toast.settingsPrefix .. "Y"), 0, 1, 0.75) * UIParent:GetHeight()
		toast:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
	else
		local ok, x, y = pcall(ChatPosition)
		if not ok then x, y = 24, 280 end
		toast:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
	end
end

-- The draggable card must have the same bounds and center as the saved
-- notification, even when it is narrower than the three placement buttons.
local function PlaceControls()
	local controls = toast.controls
	controls:ClearAllPoints()
	if (toast:GetBottom() or 0) < 30 then
		controls:SetPoint("BOTTOM", toast, "TOP", 0, 5)
	else
		controls:SetPoint("TOP", toast, "BOTTOM", 0, -5)
	end
end

local function StopMoving()
	if toast.moving then
		toast:StopMovingOrSizing()
		toast:SetUserPlaced(false)
		toast.moving = nil
		PlaceControls()
	end
end

local function HideReserve(frame)
	if not frame.waitingForTitle then return end
	frame.waitingForTitle = nil
	frame.iconReserve:Hide()
	frame.iconReserve:SetTexture(nil)
	if frame ~= toast then frame:SetScript("OnUpdate", nil) end
end

local function CheckGameIcon(frame)
	if BFL.Compat.HasAssignedTexture(frame.icon) then HideReserve(frame) end
end

-- A card can become a different game, an offline alert or Quick Join.
local function ReleaseGameIcon(frame)
	HideReserve(frame)
	local icon = frame.icon
	if not icon.BFLTitleIconAppliedKey then return end
	if C_Texture and C_Texture.ClearTitleIconTexture then
		pcall(C_Texture.ClearTitleIconTexture, icon)
	end
	icon.BFLTitleIconAppliedKey = nil
end

function Notifications:HideToast()
	if not toast then return end
	StopMoving()
	self.editing, self.onPlaced = nil, nil
	toast.resetToChat = nil
	toast.quickJoin = nil
	toast:Hide()
	ReleaseGameIcon(toast)
	toast.icon:SetTexture(nil)
	toast.title:SetText("")
	toast.detail:SetText("")
	toast.status:SetText("")
	if toast.escape then toast.escape:Hide() end
	toast.controls:Hide()
end

local function SavePosition()
	StopMoving()
	local prefix = toast.settingsPrefix
	if toast.resetToChat then
		DB:Set(prefix .. "Position", "chat")
	else
		local x, y = toast:GetCenter()
		local scale = toast:GetScale()
		DB:Set(prefix .. "X", Bound(x * scale / UIParent:GetWidth(), 0, 1, 0.5))
		DB:Set(prefix .. "Y", Bound(y * scale / UIParent:GetHeight(), 0, 1, 0.75))
		DB:Set(prefix .. "Position", "custom")
	end
	local refresh = Notifications.onPlaced
	Notifications:Dismiss()
	if refresh then refresh() end
end

local function CreateCard(parent, interactive)
	local frame = CreateFrame(interactive and "Button" or "Frame",
		interactive and "BetterFriendlistNotificationToast" or nil, parent, "BackdropTemplate")
	frame:Hide()
	frame.icon = frame:CreateTexture(nil, "ARTWORK")
	frame.stripe = frame:CreateTexture(nil, "ARTWORK")
	frame.stripe:SetWidth(3)
	frame.lines = {}
	for index, key in ipairs({ "title", "detail", "status" }) do
		local line = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlight")
		line:SetJustifyH("LEFT")
		line:SetWordWrap(false)
		line:SetMaxLines(1)
		frame[key], frame.lines[index] = line, line
	end
	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	frame.closeButton = close
	close:SetSize(22, 22)
	close:EnableMouse(interactive)
	close:SetScript("OnClick", interactive and function() Notifications:Dismiss() end or nil)
	return frame
end

local function CreateToast()
	local frame = CreateCard(UIParent, true)
	frame:SetFrameStrata("FULLSCREEN_DIALOG")
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnClick", function(self)
		if self.quickJoin then Notifications:OnQuickJoinClick() end
	end)
	frame:SetScript("OnDragStart", function(self)
		if Notifications.editing then
			self.resetToChat = nil
			self.moving = true
			self:StartMoving()
		end
	end)
	frame:SetScript("OnDragStop", StopMoving)
	frame:SetScript("OnUpdate", function(self, elapsed)
		if self.waitingForTitle then CheckGameIcon(self) end
		if Notifications.editing or self:IsMouseOver() then return end
		self.remaining = self.remaining - elapsed
		if self.remaining <= 0 then
			Notifications:Dismiss()
		elseif self.remaining < 0.3 then
			self:SetAlpha(self.remaining / 0.3)
		end
	end)
	frame.controls = CreateFrame("Frame", nil, frame)
	frame.controls:SetClampedToScreen(true)
	frame.controls:SetSize(324, 24)
	local function Action(label, x, callback)
		local button = CreateFrame("Button", nil, frame.controls, "UIPanelButtonTemplate")
		button:SetSize(106, 24)
		button:SetPoint("LEFT", x, 0)
		button:SetText(label)
		button:SetScript("OnClick", callback)
	end
	Action(APPLY, 0, SavePosition)
	Action(CANCEL, 109, function() Notifications:Dismiss() end)
	Action(RESET, 218, function()
		StopMoving()
		toast.resetToChat = true
		Place(false)
		PlaceControls()
	end)
	return frame
end

-- Keep keyboard input entirely off the live toast and combat previews.
local function EnableEditorEscape()
	if not toast.escape then
		toast.escape = CreateFrame("Frame", nil, toast.controls)
		toast.escape:EnableKeyboard(true)
		toast.escape:SetScript("OnKeyDown", function(self, key)
			if InCombatLockdown() then return end
			self:SetPropagateKeyboardInput(key ~= "ESCAPE")
			if key == "ESCAPE" then Notifications:Dismiss() end
		end)
	end
	toast.escape:SetPropagateKeyboardInput(true)
	toast.escape:Show()
end

local function Text(value)
	if BFL:IsSecret(value) or type(value) ~= "string" then return "" end
	return (value:gsub("[\r\n]+", " "))
end

local function LineSetting(index, quickJoin)
	return DB:Get(ToastPrefix(quickJoin) .. "Line" .. index) or "auto"
end

function Notifications:GetToastLineFormat(index, quickJoin)
	local value = LineSetting(index, quickJoin)
	if value == "auto" then return "%default%" end
	if value == "none" then return "" end
	if value:sub(1, 4) == "fmt:" then return value:sub(5) end
	return "%" .. value .. "%"
end

local function FormatLine(format, choices)
	-- Substitute once, so a name containing a percent sign cannot turn
	-- into another field. User punctuation is plain text, never WoW markup.
	local text = format:gsub("|", "||"):gsub("%%([a-zA-Z]+)%%", function(key)
		local value = choices[key:lower()]
		return value and value ~= "" and value or "\001"
	end)
	-- Mark missing fields so only their brackets and one adjacent separator
	-- disappear. Prefer the preceding separator when the field is in a list.
	if text:find("\001", 1, true) then
		text = text:gsub("%(%s*\001%s*%)", "\001"):gsub("%[%s*\001%s*%]", "\001")
		text = text:gsub("%s*·%s*\001", ""):gsub("%s*[,/:%-]%s*\001", "")
		text = text:gsub("\001%s*·%s*", ""):gsub("\001%s*[,/:%-]%s*", ""):gsub("\001", "")
	end
	return (text:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function ColorCharacter(choices, fields)
	local character = choices.character
	if character == "" or Text(fields.clientProgram) ~= (BNET_CLIENT_WOW or "WoW")
		or DB:Get("colorClassNames") == false then return end
	local color = BFL.ClassUtils:GetClassColorByFile(fields.classFile)
	if not color then return end
	choices.character = "|c" .. (color.colorStr or BFL.ClassUtils:GetClassColorHex(fields)) .. character .. "|r"
	-- Detail may contain only the game when the name already shows the character.
	local detail = choices.detail
	if detail ~= choices.game and detail:sub(1, #character) == character then
		local suffix = detail:sub(#character + 1)
		if suffix == "" or suffix:match("^%s*·") then choices.detail = choices.character .. suffix end
	end
end

-- The event owner already applied the display format and Streamer Mode.
-- Never look up extra account data here, even for explicitly chosen fields.
local function ResolveLines(online, name, detail, fields, native)
	local L = BFL.L
	local join = fields.quickJoin
	local choices = { name = Text(name), none = "" }
	local lines
	if join then
		choices.status, choices.activity = L.TAB_QUICK_JOIN, Text(fields.activity)
		choices.queue, choices.roles = Text(fields.queue), Text(fields.roles)
		lines = { choices.name, choices.activity, FormatLine("%queue% · %roles%", choices) }
	else
		choices.status = online and (BN_TOAST_ONLINE or L.ONLINE_STATUS) or (BN_TOAST_OFFLINE or L.OFFLINE_STATUS)
		choices.summary = string.format(online and L.NOTIF_NOW_ONLINE or L.NOTIF_NOW_OFFLINE, choices.name)
		choices.detail, choices.character, choices.game = Text(detail), Text(fields.character), Text(fields.game)
		if online then ColorCharacter(choices, fields) end
		choices.activity = online and Text(fields.activity) or ""
		lines = { native and choices.name or choices.summary, choices.detail, native and choices.status or "" }
	end
	for index = 1, 3 do
		local key = LineSetting(index, join)
		if key:sub(1, 4) == "fmt:" then
			choices.default = lines[index]
			lines[index] = FormatLine(key:sub(5), choices)
		else
			lines[index] = choices[key] or lines[index]
		end
	end
	return lines
end

local defaultLineSizes = { 14, 12, 11 }
local function LineSize(prefix, index)
	return Bound(DB:Get(prefix .. "Size" .. index), 8, 28, defaultLineSizes[index])
end

local function SetLineFont(line, index, size, native, prefix, shadow, justify)
	local manager = BFL.FontManager
	if not manager then return end
	local face = not native and DB:Get(index == 1 and "fontFriendName" or "fontFriendInfo")
	local path = manager:ResolveFontPath(face or nil)
	local flags = DB:Get(prefix .. "FontFlags" .. index, "SLUG")
	local family = manager:GetOrCreateFontFamily(path, size, flags, shadow)
	if family then
		line:SetFontObject(family)
	else
		manager:SafeSetFont(line, path, size, flags)
	end
	line:SetShadowOffset(shadow and 1 or 0, shadow and -1 or 0)
	line:SetShadowColor(0, 0, 0, shadow and 1 or 0)
	line:SetJustifyH(justify or "LEFT")
end

local function LineColor(index, palette, native)
	if index == 1 then
		if native then return 0.51, 0.77, 1 end
		return RGBA(palette.accent, 1, 0.82, 0, 1)
	elseif index == 2 then
		if native then return 0.75, 0.78, 0.83 end
		return RGBA(palette.text, 1, 1, 1, 1)
	end
	return 0.72, 0.75, 0.78
end

function Notifications:GetToastSwatch(key, quickJoin)
	local prefix = ToastPrefix(quickJoin)
	local theme = BFL:GetEffectiveTheme()
	local palette = ToastPalette(theme)
	local native = DB:Get(prefix .. "Style") == "blizzard"
	local colors = DB:Get(prefix .. "Colors") or {}
	local r, g, b, image
	if key == "background" then
		local background = DB:Get(prefix .. "Background")
		image, r, g, b = BackgroundColor(theme, palette, native, colors, ToastStyle(theme, native),
			background, ResolveMedia("background", background))
		if image == flat or colors.background or r ~= 1 or g ~= 1 or b ~= 1 then image = nil end
	elseif key == "border" then
		r, g, b = BorderColor(theme, palette, native, colors, ResolveMedia("border", DB:Get(prefix .. "Border")))
	elseif key == "online" or key == "offline" then
		r, g, b = AccentColor(palette, colors, quickJoin, key == "online")
	else
		r, g, b = LineColor(tonumber(key:match("^line([123])$")), palette, native)
		r, g, b = RGBA(colors[key], r, g, b)
	end
	return r, g, b, image
end

-- Settings shows the saved size, before the live card fits its text to the
-- available height. The summary is a single literal format, not a live name.
function Notifications:StyleToastLineSummary(line, index, quickJoin)
	local prefix = ToastPrefix(quickJoin)
	local size = LineSize(prefix, index)
	SetLineFont(line, index, size, DB:Get(prefix .. "Style") == "blizzard", prefix,
		DB:Get(prefix .. "FontShadow") == true, "RIGHT")
	local r, g, b = self:GetToastSwatch("line" .. index, quickJoin)
	line:SetTextColor(r, g, b, 1)
	line:SetWordWrap(false)
	line:SetMaxLines(1)
	return size
end

local function StripColorCode(pipes)
	-- Pairs are literal pipes. Only an unpaired pipe starts a color code.
	if #pipes % 2 == 1 then return pipes:sub(2) end
end

local function PaintLines(frame, lines, palette, colors, native, width, height, left)
	local prefix = frame.settingsPrefix
	local shadow = DB:Get(prefix .. "FontShadow") == true
	local sizes = {}
	local total, count = 0, 0
	for index, text in ipairs(lines) do
		if text ~= "" then
			sizes[index] = LineSize(prefix, index)
			total, count = total + sizes[index], count + 1
		end
	end
	-- Leave room for ascenders, outlines and spacing. Shrink the text as
	-- one block at small heights, without changing its saved sizes.
	local spacing = height < 50 and 2 or 4
	local padding = height < 50 and 8 or 14
	local room = math.floor((height - padding - (count - 1) * spacing) / 1.15)
	if total > room then
		local ratio = (room - count * 8) / (total - count * 8)
		for index, text in ipairs(lines) do
			if text ~= "" then
				sizes[index] = 8 + math.floor((sizes[index] - 8) * ratio)
			end
		end
	end
	-- The slots in sizes now hold rendered heights. Only opted-in lines
	-- need a native measurement, after setting the font, text and width.
	local blockHeight = math.max(0, count - 1) * spacing
	for index, line in ipairs(frame.lines) do
		local text, color = lines[index], colors["line" .. index]
		line:ClearAllPoints()
		line:SetShown(text ~= "")
		if text ~= "" then
			SetLineFont(line, index, sizes[index], native, prefix, shadow)
			local wrap = DB:Get(prefix .. "Wrap" .. index) == true
			line:SetWordWrap(wrap)
			line:SetNonSpaceWrap(wrap)
			line:SetMaxLines(wrap and 0 or 1)
			local r, g, b = LineColor(index, palette, native)
			if color then
				-- Explicit line colors take priority over name-format colors.
				text = text:gsub("(|+)c%x%x%x%x%x%x%x%x", StripColorCode)
					:gsub("(|+)cn[%w_]+:", StripColorCode):gsub("(|+)r", StripColorCode)
				r, g, b = RGBA(color, r, g, b)
			end
			line:SetTextColor(r, g, b, 1)
			line:SetWidth(width - left - 26)
			line:SetText(text)
			local lineHeight = sizes[index] * 1.15
			if wrap then
				local measured = line:GetStringHeight()
				if not BFL:IsSecret(measured) and type(measured) == "number" then
					lineHeight = math.max(lineHeight, math.ceil(measured))
				end
			end
			sizes[index] = lineHeight
			blockHeight = blockHeight + lineHeight
		else
			line:SetText("")
		end
	end
	height = math.max(height, math.ceil(blockHeight + padding))
	local y = (height - blockHeight) / 2
	for index, line in ipairs(frame.lines) do
		if lines[index] ~= "" then
			line:SetPoint("TOPLEFT", left, -math.floor(y + 0.5))
			y = y + sizes[index] + spacing
		end
	end
	return height
end

local function PaintGameIcon(frame, online, fields)
	local icon = frame.icon
	icon:SetTexCoord(0, 1, 0, 1)
	local client = online and fields.clientProgram
	if online and BFL.Compat.ApplyModernTitleIcon(icon, client, nil, fields.subIcon) then
		if BFL.Compat.HasAssignedTexture(icon) then return end
		-- Never call SetTexture on a native title that's still loading. Keep
		-- its binding intact, just as on a Modern friend card.
		if not frame.iconReserve then
			frame.iconReserve = frame:CreateTexture(nil, "ARTWORK", nil, 1)
			frame.iconReserve:SetAllPoints(icon)
			frame.iconReserve:SetTexCoord(0, 1, 0, 1)
		end
		icon = frame.iconReserve
		icon:Show()
		frame.waitingForTitle = true
		if frame ~= toast then frame:SetScript("OnUpdate", CheckGameIcon) end
	end
	icon:SetTexture(BFL.GetBundledGameIcon(client))
end

local function PaintCard(frame, online, name, detail, fields)
	-- Placement previews share the live card, but never its Quick Join click.
	-- Keep the settings group on each card so passive samples cannot change it.
	local prefix = ToastPrefix(fields.quickJoin)
	frame.settingsPrefix = prefix
	local native = DB:Get(prefix .. "Style") == "blizzard"
	local width = Bound(DB:Get(prefix .. "Width"), 220, 600, 340)
	local height = Bound(DB:Get(prefix .. "Height"), 24, 180, 80)
	local scale = Bound(DB:Get(prefix .. "Scale"), 50, 150, 100) / 100
	local icon = DB:Get(prefix .. "ShowIcon") ~= false
	local lines = ResolveLines(online, name, detail, fields, native)
	local count = 0
	for _, line in ipairs(lines) do if line ~= "" then count = count + 1 end end
	-- Protect only the lines that this particular event actually needs.
	-- If every line is hidden, keep an icon instead of an empty rectangle.
	if count == 0 then icon = true end
	height = math.max(height, count == 3 and 40 or count == 2 and 30 or 24)
	local theme = BFL:GetEffectiveTheme()
	local palette = ToastPalette(theme)
	local colors = DB:Get(prefix .. "Colors") or {}
	-- Base the icon width on the configured height. Growing the card to
	-- fit wrapped text must not reduce the width we just measured.
	local inset = math.min(11, math.floor(height / 5))
	local size = math.min(40, height - inset * 2)
	height = PaintLines(frame, lines, palette, colors, native, width, height, icon and size + 22 or 19)
	frame:SetSize(width, height)
	PaintSurface(frame, theme, palette, native, colors)
	local accent = colors[(fields.quickJoin or online) and "online" or "offline"]
	frame.stripe:SetShown(not native or accent ~= nil)
	frame.stripe:SetColorTexture(AccentColor(palette, colors, fields.quickJoin, online))
	frame.stripe:SetPoint("TOPLEFT", 8, -inset)
	frame.stripe:SetHeight(height - inset * 2)
	ReleaseGameIcon(frame)
	frame.icon:SetShown(icon)
	if icon then
		frame.icon:SetSize(size, size)
		frame.icon:SetPoint("TOPLEFT", 15, -(height - size) / 2)
		if fields.quickJoin then
			frame.icon:SetTexture(525134)
			frame.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
		else
			PaintGameIcon(frame, online, fields)
		end
		frame.icon:SetDesaturated(not online)
	else
		frame.icon:SetTexture(nil)
	end
	return width, height, scale
end

function Notifications:ShowToast(online, name, detail, live, fields)
	if not toast then toast = CreateToast() end
	local width, height, scale = PaintCard(toast, online, name, detail, fields or {})
	local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
	if screenWidth and screenHeight and screenWidth > 0 and screenHeight > 0 then
		scale = math.min(scale, screenWidth / width, screenHeight / height)
	end
	toast:SetScale(scale)
	toast:SetAlpha(1)
	toast.quickJoin = live and fields and fields.quickJoin
	toast.remaining = Bound(DB:Get(toast.settingsPrefix .. "Duration"), 2, 15, 5)
	if self.editing and not InCombatLockdown() then EnableEditorEscape() end
	toast.controls:SetShown(self.editing == true)
	Place(DB:Get(toast.settingsPrefix .. "Position") == "custom")
	toast:Show()
	if self.editing then PlaceControls() end
	if live then PlayEventSound(toast.quickJoin and "quickJoin" or online) end
end

local function SampleData(event)
	if event == "quickJoin" then
		local L = BFL.L
		return true, "Mira", L.ACTIVITY_DUNGEON, false, {
			quickJoin = true, activity = L.ACTIVITY_DUNGEON,
			queue = LOOKING_FOR_DUNGEON_PVEFRAME or LOOKING_FOR_DUNGEON or L.LFG_ACTIVITY,
			roles = L.FRIEND_TAGS_BLIZZARD_TANK .. ", " .. L.FRIEND_TAGS_BLIZZARD_HEALER,
		}
	elseif event then
		local game = WORLD_OF_WARCRAFT or "World of Warcraft"
		return true, "Mira", "Selya  ·  " .. game, false, {
			character = "Selya", classFile = "MAGE", game = game, clientProgram = BNET_CLIENT_WOW or "WoW",
			activity = BFL.L.SETTINGS_LEGACY_SAMPLE_ZONE,
		}
	end
	return false, "Mira", "", false, {}
end

function Notifications:Preview(online, onPlaced)
	self:Clear()
	self.editing = onPlaced ~= nil
	self.onPlaced = onPlaced
	self:ShowToast(SampleData(online))
	if not self.editing then PlayEventSound(online) end
end

function Notifications:PreviewQuickJoin()
	self:Preview("quickJoin")
end

-- Settings uses a passive child. It never dismisses a real toast, registers
-- for input, touches the live queue, or creates a timer.
function Notifications:CreateToastSample(parent)
	return CreateCard(parent, false)
end

function Notifications:UpdateToastSample(frame, event)
	local online, name, detail, _, fields = SampleData(event)
	return PaintCard(frame, online, name, detail, fields)
end
