local _, BFL = ...
if not BFL.IsForever then return end

-- Keep the Select / Context Menu chooser for other lists inside the BFL panel.
local FriendActions = BFL:RegisterModule("ForeverGamepadMenu", { buttons = {} })
local ROW_HEIGHT = 24
local INSET = 10
local PROMPT_INSET, PROMPT_HEIGHT, PROMPT_GAP = 8, 20, 12

local function GetPromptText(key, label, fallback)
	local utility = InputIconTextureSetUtility
	local textures = key and utility and utility.GetActiveInputIconButtonTextures and utility.GetActiveInputIconButtonTextures(key)
	local icon = textures and InputIconTextureState and textures[InputIconTextureState.Normal]
	local markup = icon and BFL.GetAtlasMarkup(icon, 16, 16)
	return (markup and markup ~= "" and markup or fallback) .. " " .. label
end

function FriendActions:UpdatePrompts(panel, prompts)
	local footer = self.footer
	if not panel then
		if footer then footer:Hide() end
		return
	end
	if not footer then
		footer = CreateFrame("Frame", nil, panel)
		footer:SetClampedToScreen(true)
		local background = footer:CreateTexture(nil, "BACKGROUND")
		background:SetAllPoints()
		background:SetColorTexture(0.04, 0.04, 0.04, 0.94)
		self.footer, self.promptLabels = footer, {}
	elseif footer:GetParent() ~= panel then
		footer:SetParent(panel)
	end
	footer:SetFrameLevel(panel:GetFrameLevel() + 1)
	local width = panel:GetWidth()
	local contentWidth = math.max(1, width - 2 * PROMPT_INSET)
	local x, row = 0, 0
	for index, prompt in ipairs(prompts) do
		local label = self.promptLabels[index]
		if not label then
			label = footer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			label:SetJustifyH("LEFT")
			label:SetWordWrap(false)
			label:SetMaxLines(1)
			self.promptLabels[index] = label
		end
		label:SetText(GetPromptText(prompt[1], prompt[2], prompt[3]))
		local labelWidth = math.min(contentWidth, math.ceil(label:GetUnboundedStringWidth()) + 1)
		if x > 0 and x + labelWidth > contentWidth then
			x, row = 0, row + 1
		end
		label:ClearAllPoints()
		label:SetPoint("TOPLEFT", PROMPT_INSET + x, -4 - row * PROMPT_HEIGHT)
		label:SetWidth(labelWidth)
		label:Show()
		x = x + labelWidth + PROMPT_GAP
	end
	for index = #prompts + 1, #self.promptLabels do self.promptLabels[index]:Hide() end
	local height = (row + 1) * PROMPT_HEIGHT + 8
	footer:SetSize(width, height)
	footer:ClearAllPoints()
	if (panel:GetBottom() or 0) >= height + 4 then
		footer:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -4)
	else
		footer:SetPoint("BOTTOMLEFT", panel, "TOPLEFT", 0, 4)
	end
	footer:Show()
end

function FriendActions:IsOpen(panel)
	return self.panel == panel and self.frame and self.frame:IsShown()
end

function FriendActions:CreateFrame(panel)
	local frame = CreateFrame("Frame", nil, panel, "BackdropTemplate")
	frame:Hide()
	frame:SetPoint("CENTER", panel, "CENTER")
	frame:SetFrameLevel(panel:GetFrameLevel() + 30)
	frame:EnableMouse(true)
	frame:SetBackdrop({
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 14, insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})
	local background = frame:CreateTexture(nil, "BACKGROUND")
	background:SetPoint("TOPLEFT", 4, -4)
	background:SetPoint("BOTTOMRIGHT", -4, 4)
	background:SetColorTexture(0.06, 0.06, 0.06, 1)

	local scrollFrame = CreateFrame("ScrollFrame", nil, frame)
	scrollFrame:SetPoint("TOPLEFT", INSET, -INSET)
	scrollFrame:SetPoint("BOTTOMRIGHT", -INSET, INSET)
	local content = CreateFrame("Frame", nil, scrollFrame)
	scrollFrame:SetScrollChild(content)
	self.frame, self.scrollFrame, self.content = frame, scrollFrame, content
	return frame
end

function FriendActions:AcquireButton(index)
	local button = self.buttons[index]
	if button then return button end

	button = CreateFrame("Button", nil, self.content)
	button:SetHeight(ROW_HEIGHT)
	button:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
	button:SetPoint("TOPRIGHT", 0, -(index - 1) * ROW_HEIGHT)
	button:SetNormalFontObject(GameFontHighlightSmall)
	button:SetDisabledFontObject(GameFontDisableSmall)
	button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight", "ADD")
	button:SetScript("OnClick", function(control) self:Activate(control) end)
	button:SetMotionScriptsWhileDisabled(true)
	self.buttons[index] = button
	return button
end

function FriendActions:ReleaseButtons()
	if self.moveTimer then
		self.moveTimer:Cancel()
		self.moveTimer = nil
	end
	self.gamepad:ClearSelection()
	for _, button in ipairs(self.buttons) do
		button.item = nil
		button:Hide()
	end
end

function FriendActions:Render()
	self:ReleaseButtons()
	local page = self.pages[#self.pages]
	local width = math.min(320, math.max(1, self.panel:GetWidth() - 2 * INSET))
	local height = math.min(350, math.max(1, self.panel:GetHeight() - 2 * INSET))
	self.frame:SetSize(width, math.min(height, #page.items * ROW_HEIGHT + 2 * INSET))
	self.content:SetSize(math.max(1, width - 2 * INSET), math.max(1, #page.items * ROW_HEIGHT))
	self.scrollFrame:SetVerticalScroll(0)
	self.actions = {}
	for index, item in ipairs(page.items) do
		local button = self:AcquireButton(index)
		local enabled = not item.disabled and not item.isTitle and (item.func or item.menuList)
		button.item, button.actionIndex = item, nil
		button:SetEnabled(enabled and true or false)
		button:SetDisabledFontObject(item.isTitle and GameFontNormalSmall or GameFontDisableSmall)
		local label = not BFL:IsSecret(item.text) and type(item.text) == "string" and item.text or ""
		local checked = item.checked
		if type(checked) == "function" then checked = checked() end
		if not item.notCheckable then label = (checked and "[+] " or "[-] ") .. label end
		if item.menuList then label = label .. "  >" end
		button:SetText(label)
		local text = button:GetFontString()
		if text then
			text:ClearAllPoints()
			text:SetPoint("LEFT", 6, 0)
			text:SetPoint("RIGHT", -6, 0)
			text:SetJustifyH("LEFT")
			text:SetMaxLines(1)
			text:SetWordWrap(false)
		end
		button:Show()
		if enabled then
			self.actions[#self.actions + 1] = { button = button, row = index }
			button.actionIndex = #self.actions
		end
	end
	self.frame:Show()
	SmartNavigation:RefreshButtonGroups(self.panel)
	self:Focus(page.index or 1)
end

function FriendActions:Focus(index)
	if #self.actions == 0 then return end
	local page = self.pages[#self.pages]
	index = index or page.index or 1
	index = math.max(1, math.min(#self.actions, index))
	page.index = index
	local action = self.actions[index]
	local offset = self.scrollFrame:GetVerticalScroll()
	local top = (action.row - 1) * ROW_HEIGHT
	local bottom = top + ROW_HEIGHT
	local height = self.scrollFrame:GetHeight()
	if top < offset then
		self.scrollFrame:SetVerticalScroll(top)
	elseif bottom > offset + height then
		self.scrollFrame:SetVerticalScroll(bottom - height)
	end
	if SmartNavigation.SetScrollFrameForFrame then
		SmartNavigation:SetScrollFrameForFrame(self.panel, self.scrollFrame)
	end
	self.gamepad:FocusControl(self.panel, action.button)
end

function FriendActions:QueueMove(step)
	if self.moveTimer then return true end
	self.moveTimer = C_Timer.NewTimer(0, function()
		self.moveTimer = nil
		if not self.panel or not self.gamepad:CanUsePanel(self.panel) then return end
		local page = self.pages[#self.pages]
		self:Focus((page.index or 1) + step)
	end)
	return true
end

function FriendActions:Activate(button)
	if not self.panel or not self.canAct() then
		self:Close()
		return
	end
	local item = button.item
	if not item or item.isTitle or item.disabled then return end
	if item.menuList then
		self.pages[#self.pages + 1] = { items = item.menuList }
		self:Render()
	elseif item.func then
		if not item.keepShownOnClick then self:Close() end
		item.func(button, item.arg1, item.arg2)
		if item.keepShownOnClick and self.panel then self:Render() end
	end
end

function FriendActions:Back()
	if #self.pages > 1 then
		table.remove(self.pages)
		self:Render()
	else
		self:Close()
	end
end

function FriendActions:Close(restore)
	local panel, bookmark = self.panel, self.bookmark
	if not panel then return end
	self:ReleaseButtons()
	self.frame:Hide()
	self.panel, self.pages, self.actions, self.bookmark, self.canAct = nil, nil, nil, nil, nil
	if SmartNavigation.SetScrollFrameForFrame and self.gamepad:CanUsePanel(panel) then
		SmartNavigation:SetScrollFrameForFrame(panel, nil)
	end
	if restore ~= false then self.gamepad:QueueRootReturn(bookmark) end
end

function FriendActions:Open(gamepad, panel, items, bookmark, canAct)
	if self.panel then self:Close(false) end
	self.gamepad, self.panel, self.bookmark, self.canAct = gamepad, panel, bookmark, canAct
	self.pages = { { items = items } }
	if not self.frame then self:CreateFrame(panel) end
	self:Render()
end
