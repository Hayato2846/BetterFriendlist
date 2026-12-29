-- Contact-specific choices and the global spec palette share one lazy window.
local _, BFL = ...
local Editor = BFL:RegisterModule("KnownCharacterEditor", {})
local STAR = "Interface\\AddOns\\BetterFriendlist\\Icons\\star"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local ROW_HEIGHT = 46
local function Known() return BFL:GetModule("KnownCharacters") end

local function Text(parent, font, width)
	local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	text:SetJustifyH("LEFT")
	if width then text:SetWidth(width); text:SetWordWrap(false) end
	return text
end

local function Icon(parent, size, anchor, offset)
	local texture = parent:CreateTexture(nil, "ARTWORK")
	texture:SetSize(size, size)
	texture:SetPoint(anchor, parent, anchor, offset, 0)
	return texture
end

local function SetClass(texture, class)
	texture:SetTexCoord(0, 1, 0, 1)
	if not class or not BFL.ClassUtils:ApplyClassIcon(texture, class.classFile, nil, true) then
		texture:SetTexture(QUESTION)
	end
end

local function SetSpec(texture, class, choice)
	texture:SetTexCoord(0, 1, 0, 1)
	if type(choice.id) == "string" then
		BFL.SetRoleIconTexture(texture, choice.role, false)
		return
	end
	local packs = BFL:GetModule("ClassIconPacks")
	if packs and packs:ApplySpec(texture, class.classFile, choice.id) then return end
	texture:SetTexture(choice.icon or QUESTION)
	texture:SetTexCoord(0.06, 0.94, 0.06, 0.94)
end

local function Tint(text, class)
	if class then
		local c = BFL.ClassUtils:GetClassColorForFriend(class)
		text:SetTextColor(c.r, c.g, c.b)
	else
		text:SetTextColor(1, 1, 1)
	end
end

local function Hint(button, label)
	button.hint = label
	button:SetScript("OnEnter", function(self)
		if self.hint then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.hint, 1, 0.82, 0, 1, true)
			GameTooltip:Show()
		end
	end)
	button:SetScript("OnLeave", function(self)
		if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
	end)
end

local function Row(parent, height)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(height)
	row.bg = row:CreateTexture(nil, "BACKGROUND")
	row.bg:SetAllPoints()
	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	hover:SetColorTexture(1, 0.82, 0.4, 0.14)
	row:SetHighlightTexture(hover)
	return row
end

local function ListRow(parent, index)
	local row = Row(parent, ROW_HEIGHT - 2)
	row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
	row:SetPoint("RIGHT")
	row.icon = Icon(row, 30, "LEFT", 7)
	row.title = Text(row, "GameFontNormal", 160)
	row.title:SetPoint("LEFT", 45, 8)
	row.detail = Text(row, "GameFontHighlightSmall", 160)
	row.detail:SetPoint("LEFT", 45, -9)
	row.main = Icon(row, 16, "RIGHT", -5)
	row.main:SetTexture(STAR)
	row:SetScript("OnClick", function(self)
		if Editor.colors then Editor.colorClass = self.class else Editor.selected = self.nameKey end
		Editor:Refresh()
	end)
	Hint(row)
	return row
end

local function ChoiceRow(parent, index)
	local row = Row(parent, 39)
	row:SetPoint("TOPLEFT", 12, -119 - (index - 1) * 42)
	row:SetPoint("RIGHT", -12, 0)
	row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
	row.check:SetSize(26, 26)
	row.check:SetPoint("LEFT", 4, 0)
	row.check:EnableMouse(false)
	row.icon = Icon(row, 29, "LEFT", 36)
	row.title = Text(row, "GameFontHighlight", 231)
	row.title:SetPoint("LEFT", 74, 0)
	row.role = Text(row, "GameFontHighlightSmall", 110)
	row.role:SetPoint("RIGHT", -43, 0)
	row.role:SetJustifyH("RIGHT")
	row.star = CreateFrame("Button", nil, row)
	row.star:SetPoint("RIGHT", -4, 0)
	row.star:SetSize(32, 32)
	row.star.icon = Icon(row.star, 20, "CENTER", 0)
	row.star.icon:SetTexture(STAR)
	row.star:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	Hint(row.star, BFL.L.KC_PREFERRED)
	row.swatch = Icon(row, 19, "RIGHT", -10)
	Hint(row)
	row:SetScript("OnClick", function() Editor:Choose(row, false) end)
	row.star:SetScript("OnClick", function() Editor:Choose(row, true) end)
	return row
end

local function Button(parent, label, width, callback)
	local button = BFL.SettingsComponents:CreateButton(parent, label, callback)
	button:SetSize(width, 26)
	return button
end

function Editor:Create()
	if self.frame then return self.frame end
	local f = CreateFrame("Frame", "BetterFriendlistKnownCharacterFrame", UIParent, "ButtonFrameTemplate")
	self.frame = f
	f:Hide()
	f:SetSize(804, 506)
	f:SetPoint("CENTER")
	f:SetClampedToScreen(true)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:HookScript("OnHide", function() self:Release() end)
	if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
	if ButtonFrameTemplate_HideAttic then ButtonFrameTemplate_HideAttic(f) end
	if f.PortraitContainer then f.PortraitContainer:Hide() end
	if f.Inset then f.Inset:Hide() end
	f.title = f.TitleContainer and f.TitleContainer.TitleText or f.TitleText
	if not f.title then f.title = Text(f, "GameFontNormal"); f.title:SetPoint("TOP", 0, -7) end
	if UISpecialFrames then table.insert(UISpecialFrames, f:GetName()) end

	local left = CreateFrame("Frame", nil, f)
	f.CategoryList = left
	left:SetPoint("TOPLEFT", 15, -38)
	left:SetSize(268, 406)
	f.panel = f:CreateTexture(nil, "ARTWORK")
	f.panel:SetPoint("TOPLEFT", 9, -28)
	f.panel:SetPoint("BOTTOMRIGHT", -10, 55)
	f.panel:SetColorTexture(0.035, 0.045, 0.06, 0.84)
	f.count = Text(left, "GameFontNormal", 260)
	f.count:SetPoint("TOPLEFT", 5, -4)
	f.scroll = BFL:GetModule("Settings"):CreateSettingsScrollFrame(left)
	f.scroll:SetPoint("TOPLEFT", 1, -28)
	f.scroll:SetPoint("BOTTOMRIGHT", -27, 41)
	f.content = CreateFrame("Frame", nil, f.scroll)
	f.content:SetSize(240, 1)
	f.scroll:SetScrollChild(f.content)
	f.list = {}
	f.add = Button(left, BFL.L.KC_ADD, 247, function() self:Prompt("add") end)
	f.add:SetPoint("BOTTOMLEFT", 1, 2)

	local right = CreateFrame("Frame", nil, f)
	f.right = right
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 15, 0)
	right:SetPoint("BOTTOMRIGHT", -14, 62)
	f.avatar = right:CreateTexture(nil, "ARTWORK")
	f.avatar:SetSize(45, 45)
	f.avatar:SetPoint("TOPLEFT", 12, -6)
	f.name = Text(right, "GameFontNormalLarge", 393)
	f.name:SetPoint("TOPLEFT", 68, -9)
	f.info = Text(right, "GameFontHighlightSmall", 395)
	f.info:SetPoint("TOPLEFT", 68, -33)
	f.subtitle = Text(right, "GameFontNormal", 448)
	f.subtitle:SetPoint("TOPLEFT", 13, -95)
	f.preference = Text(right, "GameFontHighlightSmall", 455)
	f.preference:SetPoint("TOPLEFT", 13, -63)
	f.notice = Text(right, "GameFontHighlight")
	f.notice:SetWidth(448)
	f.notice:SetPoint("TOPLEFT", 14, -145)
	f.current = Button(right, BFL.L.KC_LINK_CURRENT, 454, function() self:Link(true) end)
	f.current:SetPoint("TOPLEFT", 12, -294)
	f.main = Button(right, BFL.L.KC_SELECT_MAIN, 283, function()
		if self:Valid(true) then
			local name
			if not self.isMain then name = self.entry.name end
			if Known():SetMain(self.session.subject, name) then self:Refresh(true) end
		end
	end)
	f.main:SetPoint("TOPLEFT", 12, -328)
	f.remove = Button(right, BFL.L.KC_UNLINK, 161, function() self:Prompt("remove") end)
	f.remove:SetPoint("TOPRIGHT", -12, -328)
	-- Keep the contact-wide destructive action separate from the selected character.
	f.forget = CreateFrame("Button", nil, right)
	f.forget:SetSize(428, 26)
	f.forget:SetPoint("TOP", 0, -367)
	f.forget:SetNormalFontObject("BetterFriendlistFontNormalSmall")
	f.forget:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
	f.forget:SetText(BFL.L.KC_CLEAR_CONTACT)
	f.forget:SetScript("OnClick", function() self:Prompt("forget") end)
	f.reset = Button(right, BFL.L.KC_SPEC_RESET, 454, function()
		if self.colors then Known():ResetSpecColors(self.colorClass); self:RefreshColors() end
	end)
	f.reset:SetPoint("TOPLEFT", 12, -364)
	f.options = {}
	f.roles = Text(f, "GameFontHighlight", 611)
	f.roles:SetPoint("BOTTOMLEFT", 21, 22)
	f.close = Button(f, DONE or CLOSE, 126, function() f:Hide() end)
	f.close:SetPoint("BOTTOMRIGHT", -18, 15)
	f.resume = Button(f, BFL.L.KC_RESUME, 282, function()
		if self:Valid() and Known():Resume(self.session.subject) then self:Refresh() end
	end)
	f.resume:SetPoint("BOTTOMLEFT", 15, 15)
	local rule = BFL:GetModule("LegacySettingsStyle"):CreateRule(f)
	rule:SetPoint("BOTTOMLEFT", 15, 52)
	rule:SetPoint("BOTTOMRIGHT", -15, 52)
	rule:SetHeight(1)
	rule:SetColorTexture(1, 0.85, 0.56, 0.3)
	self:CreatePrompt()
	return f
end

function Editor:ClassPicker()
	local f = self.frame
	if f.picker then return f.picker end
	local options = { labels = {}, values = {}, getSelectionText = function()
		return self.class and self.class.name or BFL.L.KC_CHOOSE_CLASS
	end }
	for i, class in ipairs(Known():GetClasses()) do
		options.labels[i], options.values[i] = class.name, class.id
	end
	if #options.values == 0 then return end
	local picker = BFL.SettingsComponents:CreateDropdown(f.right, BFL.L.SORT_CLASS, options,
		function(id) return self.class and self.class.id == id end,
		function(id)
			if not self:Valid(true) or self.colors then return end
			for _, class in ipairs(Known():GetClasses()) do
				if class.id == id and class ~= self.class then
					if self.entry.specs and Known():HasSpecCatalog() then
						self:Prompt("class", class)
					else
						Known():SetSpecClass(self.session, self.entry, class)
						self:Refresh()
					end
					return
				end
			end
		end, 235)
	picker:SetPoint("TOP", 0, -52)
	f.picker = picker
	return picker
end

function Editor:CreatePrompt()
	local f = self.frame
	local panel = CreateFrame("Frame", nil, f)
	f.prompt = panel
	panel:SetAllPoints()
	panel:SetFrameLevel(f:GetFrameLevel() + 40)
	panel:EnableMouse(true)
	panel:EnableMouseWheel(true)
	local shade = panel:CreateTexture(nil, "BACKGROUND")
	shade:SetAllPoints()
	shade:SetColorTexture(0, 0, 0, 0.91)
	panel.message = Text(panel)
	panel.message:SetWidth(560)
	panel.message:SetJustifyH("CENTER")
	panel.message:SetPoint("BOTTOM", panel, "CENTER", 0, 36)
	panel.input = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
	panel.input:SetSize(360, 28)
	panel.input:SetPoint("CENTER")
	panel.input:SetMaxLetters(128)
	panel.input:SetAutoFocus(false)
	panel.cancel = Button(panel, CANCEL, 175, function() self:Dismiss() end)
	panel.cancel:SetPoint("TOPRIGHT", panel, "CENTER", -6, -34)
	panel.accept = Button(panel, ACCEPT, 175, function() self:Accept() end)
	panel.accept:SetPoint("TOPLEFT", panel, "CENTER", 6, -34)
	panel.input:SetScript("OnEnterPressed", function() self:Accept() end)
	panel.input:SetScript("OnEscapePressed", function() self:Dismiss() end)
	panel:Hide()
end

function Editor:Dismiss()
	local prompt = self.frame.prompt
	self.action, self.pendingClass = nil, nil
	prompt:Hide()
	prompt.input:ClearFocus()
	prompt.input:SetText("")
	prompt.message:SetText("")
end

function Editor:Prompt(action, class)
	if not self:Valid(action == "remove" or action == "class") then return end
	self.action, self.pendingClass = action, class
	local prompt, L = self.frame.prompt, BFL.L
	local message = L.KC_PROMPT
	if action == "class" then message = L.KC_CLASS_CONFIRM:format(self.entry.name, class.name)
	elseif action == "remove" then message = L.KC_UNLINK_CONFIRM:format(self.entry.name)
	elseif action == "forget" then message = L.KC_CONTACT_CONFIRM end
	prompt.message:SetText(message)
	prompt.input:SetShown(action == "add")
	prompt.accept:SetText(action == "add" and L.KC_ADD or ACCEPT)
	prompt:Show()
	if action == "add" then prompt.input:SetFocus() end
end

function Editor:Accept()
	local action = self.action
	if not action or not self:Valid(action == "remove" or action == "class") then return end
	if action == "add" then self:Link(false); return end
	local ok
	if action == "class" then
		ok = Known():SetSpecClass(self.session, self.entry, self.pendingClass, true)
	elseif action == "remove" then
		ok = Known():Remove(self.session.subject, self.entry.name)
	else
		ok = Known():ClearContact(self.session.subject)
	end
	self:Dismiss()
	self:Refresh(true)
	if not ok then self.frame.roles:SetText(BFL.L.SOCIAL_VIEW_UNAVAILABLE) end
end

function Editor:Link(current)
	if not self:Valid() then return end
	local ok, reason, name
	if current then ok, reason, name = Known():LinkCurrent(self.session)
	else ok, reason, name = Known():AddManual(self.session.subject, self.frame.prompt.input:GetText()) end
	if not ok then
		local label = current and self.frame.roles or self.frame.prompt.message
		label:SetText(reason or BFL.L.KC_INVALID)
		return
	end
	self.selected = name:lower()
	self:Dismiss()
	self:Refresh(true)
end

function Editor:Valid(requireEntry)
	if not self.session then return false end
	if not Known():IsEditorCurrent(self.session, requireEntry and self.entry) then self:Hide(); return false end
	return not requireEntry or self.entry ~= nil
end

function Editor:Choose(row, prefer)
	if not row.choice or self.action then return end
	if self.colors then
		Known():PickSpecColor(self.colorClass, row.choice)
	elseif self:Valid(true) then
		if Known():GetSpecClass(self.entry) == self.class then
			Known():ToggleSpec(self.session, self.entry, row.choice, prefer)
		end
		self:Refresh()
	end
end

function Editor:Release()
	local f = self.frame
	self:Dismiss()
	self.session, self.entry, self.selected, self.class, self.isMain = nil, nil, nil, nil, nil
	self.colors, self.colorClass = nil, nil
	for _, row in ipairs(f.list) do
		if GameTooltip:GetOwner() == row then GameTooltip:Hide() end
		row.hint, row.nameKey, row.class = nil, nil, nil
		row.title:SetText("")
		row.detail:SetText("")
		row:Hide()
	end
	for _, row in ipairs(f.options) do
		if GameTooltip:GetOwner() == row or GameTooltip:GetOwner() == row.star then GameTooltip:Hide() end
		row.choice = nil
		row:Hide()
	end
	f.title:SetText("")
	f.name:SetText("")
	f.info:SetText("")
	f.current:SetText("")
	f.roles:SetText("")
	f.count:SetText("")
	f.preference:SetText("")
end

function Editor:Hide()
	if self.frame then self.frame:Hide() end
end

function Editor:RefreshAppearance()
	local f = self.frame
	if not f then return end
	local style = BFL:GetModule("LegacySettingsStyle")
	style:SkinAuxiliaryWindow(f, nil, f.scroll)
	local theme, modern, palette = style:GetWindowStyle()
	style:RefreshWindowBackground(f, theme, modern, palette)
	f.panel:SetShown(theme == "blizzard")
	if f.BFL_ModernSettingsBackgrounds then
		f.BFL_ModernSettingsBackgrounds.topFade:Hide()
		f.BFL_ModernSettingsBackgrounds.bottomFade:Hide()
	end
	style:SkinActions({f.add, f.close, f.main, f.remove, f.resume, f.reset, f.current,
		f.prompt.accept, f.prompt.cancel}, f.prompt.input)
end

function Editor:Open(session)
	local f = self:Create()
	f:Hide()
	self.session, self.colors = session, not session
	self.selected = session and session.current and session.current:lower()
	self.colorClass = self.colors and Known():GetClasses()[1]
	local scale = math.min(1, (UIParent:GetWidth() - 24) / f:GetWidth(), (UIParent:GetHeight() - 24) / f:GetHeight())
	f:SetScale(math.max(0.5, scale))
	self:RefreshAppearance()
	f:Show()
	f:Raise()
	f.scroll:SetVerticalScroll(0)
	self:Refresh(true)
end

function Editor:ShowContact(session)
	if Known():IsEditorCurrent(session) then self:Open(session) end
end

function Editor:ShowColors()
	if InCombatLockdown() or not Known():HasSpecCatalog() then return end
	local store = Known():GetStore(true)
	if not store then return end
	Known():SanitizeSpecColors(store)
	self:Open()
end

local function SetColorRow(row, class)
	local hex = Known():GetSpecColor(class, row.choice)
	local r, g, b = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5), 16) / 255
	row.swatch:SetColorTexture(r, g, b, 1)
	row.title:SetTextColor(r, g, b)
end

function Editor:RefreshColors()
	if not self.colors then return end
	for _, row in ipairs(self.frame.options) do
		if row.choice then SetColorRow(row, self.colorClass) end
	end
end

function Editor:RefreshChoices()
	local f, known, L = self.frame, Known(), BFL.L
	local class, entry = self.class, self.entry
	local specs = known:HasSpecCatalog()
	local choices = (self.colors or entry) and known:GetSpecChoices(class) or {}
	f.subtitle:SetText(self.colors and L.KC_SPEC_COLORS or specs and L.KC_SPECS or L.KC_CHARACTER_ROLES)
	f.notice:SetShown(#choices == 0)
	if #choices == 0 then
		local reason = not self.colors and not entry and L.KC_EMPTY or
			(not class and not self.colors and L.KC_CHOOSE_CLASS or L.SOCIAL_VIEW_UNAVAILABLE)
		f.notice:SetText(reason)
	end
	for index, choice in ipairs(choices) do
		local row = f.options[index] or ChoiceRow(f.right, index)
		f.options[index], row.choice = row, choice
		local selected = entry and entry.specs and entry.specs[choice.id]
			and (not specs or not entry.specClass or class and entry.specClass == class.id)
		row.bg:SetColorTexture(0.95, 0.68, 0.3, selected and 0.14 or 0.035)
		row.title:SetText(choice.label)
		row.hint = choice.label
		row.title:SetTextColor(1, 1, 1)
		row.role:SetText(specs and (BFL.GetRoleIconMarkup(choice.role, 16) or "") .. " " .. known:GetRoleName(choice.role) or "")
		row.check:SetShown(not self.colors)
		row.check:SetChecked(not not selected)
		row.star:SetShown(not self.colors and specs)
		local favorite = selected and entry.preferredSpec == choice.id
		row.star.icon:SetDesaturated(not favorite)
		row.star.icon:SetAlpha(favorite and 1 or 0.42)
		row.swatch:SetShown(self.colors)
		SetSpec(row.icon, class, choice)
		if self.colors then SetColorRow(row, class) end
		row:Show()
	end
	for index = #choices + 1, #f.options do
		f.options[index].choice = nil
		f.options[index]:Hide()
	end
end

function Editor:RefreshList(entries, reveal)
	local f, known = self.frame, Known()
	local found, selectedIndex
	for i, entry in ipairs(entries) do
		local row = f.list[i] or ListRow(f.content, i)
		f.list[i] = row
		local class = self.colors and entry or known:GetSpecClass(entry)
		local key = not self.colors and entry.name:lower()
		local selected = self.colors and class == self.colorClass or not self.colors and self.selected == key
		row.class, row.nameKey, row.hint = class, key, entry.name
		row.bg:SetColorTexture(1, 0.72, 0.27, selected and 0.23 or 0.035)
		row.main:SetShown(entry.isMain == true)
		SetClass(row.icon, class)
		local name, realm
		if not self.colors and not BFL.IsForever then name, realm = entry.name:match("^([^-]+)%-(.+)$") end
		row.title:SetText(name or entry.name)
		Tint(row.title, class)
		local current = not self.colors and self.session.online and self.session.current and self.session.current:lower() == key
		local line = realm or (not self.colors and class and class.name) or ""
		if current then line = "|cff62d990" .. BFL.L.ONLINE_STATUS .. "|r" .. (line ~= "" and "  " .. line or "") end
		row.detail:SetText(line)
		row.title:ClearAllPoints()
		row.title:SetPoint("LEFT", 45, line == "" and 0 or 8)
		row:Show()
		if selected then found, selectedIndex = entry, i end
	end
	for i = #entries + 1, #f.list do
		local row = f.list[i]
		row.nameKey, row.hint, row.class = nil, nil, nil
		row.title:SetText(""); row.detail:SetText(""); row:Hide()
	end
	f.content:SetHeight(math.max(1, #entries * ROW_HEIGHT))
	local offset, height = f.scroll:GetVerticalScroll(), f.scroll:GetHeight()
	if reveal and selectedIndex then
		offset = math.min((selectedIndex - 1) * ROW_HEIGHT, math.max(offset, selectedIndex * ROW_HEIGHT - height))
	end
	f.scroll:SetVerticalScroll(math.max(0, math.min(offset, #entries * ROW_HEIGHT - height)))
	return found
end

function Editor:Refresh(reveal)
	local f, known, L = self.frame, Known(), BFL.L
	if not f or not f:IsShown() or (not self.colors and not self:Valid()) then return end
	local s = self.session
	local entries = self.colors and known:GetClasses() or known:GetEntries(s.subject)
	local group = s and s.store.contacts[s.owner]
	if s and (not self.selected or not group or not group.characters[self.selected]) then
		self.selected = entries[1] and entries[1].name:lower()
	end
	local selected = self:RefreshList(entries, reveal)
	self.entry = s and selected and group.characters[self.selected] or nil
	self.isMain = selected and selected.isMain
	local class, observed
	if self.entry then class, observed = known:GetSpecClass(self.entry) else class = self.colorClass end
	self.class = class
	f.title:SetText(self.colors and L.KC_SPEC_COLORS or L.KC_TITLE .. (s.label and "  •  " .. s.label or ""))
	f.count:SetText(self.colors and L.SORT_CLASS or L.KC_TITLE .. "   " .. #entries .. " / 20")
	f.name:SetText(selected and selected.name or L.KC_TITLE)
	Tint(f.name, class)
	SetClass(f.avatar, class)
	local info = class and class.name or ""
	if self.entry then
		if self.entry.level then info = info .. "   " .. L.LEVEL_FORMAT:format(self.entry.level) end
		if self.entry.source == "manual" then info = L.KC_MANUAL:format(info) end
		if self.entry.lastSeen then
			local ok, stamp = pcall(date, "%x", self.entry.lastSeen)
			if ok then info = L.KC_OBSERVED:format(info, stamp) end
		end
	end
	f.info:SetText(self.colors and L.KC_SPECS or info)

	local changeClass = self.entry and not observed
	f.preference:SetText("")
	if not changeClass and self.entry and known:HasSpecCatalog() then
		local marked
		for _, choice in ipairs(known:GetSpecChoices(class)) do
			if self.entry.preferredSpec == choice.id then marked = choice.label; break end
		end
		f.preference:SetText("|TInterface\\AddOns\\BetterFriendlist\\Icons\\star:14:14|t " .. L.KC_PREFERRED .. ": " .. (marked or "-"))
	end
	if changeClass then
		local picker = self:ClassPicker()
		if picker then BFL.SetDropdownText(picker.DropDown, class and class.name or L.KC_CHOOSE_CLASS) end
	end
	if f.picker then f.picker:SetShown(not not changeClass) end
	f.add:SetShown(not self.colors)
	f.main:SetShown(self.entry ~= nil)
	f.main:SetText(self.isMain and L.KC_CLEAR_MAIN or L.KC_SELECT_MAIN)
	f.remove:SetShown(self.entry ~= nil)
	f.forget:SetShown(not self.colors and #entries > 0)
	f.reset:SetShown(self.colors and class ~= nil)
	local offer = s and s.current and not (group and group.characters[s.current:lower()])
	f.current:SetShown(not not offer)
	f.current:SetText(offer and L.KC_LINK_CURRENT:format(s.current) or "")
	local resume = s and s.store.suppressed[s.owner] == true and s.store.observeBattleNet == true
	f.resume:SetShown(not not resume)
	f.roles:ClearAllPoints()
	f.roles:SetPoint("BOTTOMLEFT", resume and 310 or 21, 22)
	f.roles:SetWidth(resume and 335 or 610)
	f.roles:SetWordWrap(true)
	local summary = s and known:GetSpecSummary(s.subject, entries)
	f.roles:SetText(self.colors and L.KC_COLORS_HELP or L.KC_ACCOUNT_ROLES .. ": " .. (summary and summary.accountroles or "-"))
	self:RefreshChoices()
end
