local _, namespace = ...
local BFL = namespace.BFL
local Components = BFL.SettingsComponents
local AttachDarkDropdownData, CHECKBOX_X_OFFSET, COLOR_SWATCH_BUTTON_SIZE, COMPONENT_HEIGHT, CONTROL_GAP,
	CreateClassicDropdown, DROPDOWN_MAX_HEIGHT, DROPDOWN_X_OFFSET, FIXED_CONTROL_WIDTH,
	GetDefaultDropdownFontObject, GetDropdownFontObject, GetResolvedFontFlags, L, LayoutStepperSlider,
	PADDING_LEFT, PADDING_RIGHT, SLIDER_HEIGHT, SLIDER_VALUE_WIDTH, SafeSetFont, BuildFrame, BuildRegion, BindBuildScript, BindSlider =
	Components.GetEditorSources()
Components.GetEditorSources = nil

local function GetAccentColor(fallbackR, fallbackG, fallbackB, fallbackA)
	if BFL.GetThemeAccentColor then
		return BFL:GetThemeAccentColor(fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1)
	end
	return fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1
end

-- ========================================
-- COLOR PICKER (Label Left, Button Right - Grid Aligned)
-- ========================================
local BindColorSwatch

function Components:CreateColorPicker(parent, labelText, initialColor, callback, opts)
	opts = opts or {}
	local holder = BuildFrame("CreateColorPicker.holder", "Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder.BFL_SettingDescriptions = opts.tooltipDesc and { opts.tooltipDesc }

	holder:SetHeight(COMPONENT_HEIGHT)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Label
	local label = BuildRegion("CreateColorPicker.label", holder, "FontString", nil, "OVERLAY", "BetterFriendlistFontHighlight")
	label:SetJustifyH("LEFT")
	label:SetText(labelText)

	-- Color Button anchored RIGHT
	local colorButton
	if opts.actionText then
		colorButton = self:CreateButton(holder, opts.actionText)
		local text = colorButton:GetFontString()
		colorButton:SetWidth(math.ceil(text:GetStringWidth()) + 46)
		text:ClearAllPoints()
		text:SetPoint("LEFT", colorButton, "LEFT", 10, 0)
		text:SetPoint("RIGHT", colorButton, "RIGHT", -28, 0)
	else
		colorButton = BuildFrame("CreateColorPicker.colorButton", "Button", nil, holder)
		colorButton:SetSize(COLOR_SWATCH_BUTTON_SIZE, COLOR_SWATCH_BUTTON_SIZE)
	end
	local resetButton
	if opts.resetText then
		resetButton = self:CreateButton(holder, opts.resetText, function() opts.resetCallback(holder) end)
		resetButton:SetWidth(math.max(64, math.ceil(resetButton:GetFontString():GetStringWidth()) + 24))
		resetButton:SetPoint("RIGHT", colorButton, "LEFT", -CONTROL_GAP, 0)
		holder.resetButton = resetButton
	end

	local function AnchorLabel()
		label:ClearAllPoints()
		label:SetPoint("LEFT", holder, "LEFT", 0, 0)
		local leftmostControl = resetButton and resetButton:IsShown() and resetButton or colorButton
		label:SetPoint("RIGHT", leftmostControl, "LEFT", -CONTROL_GAP, 0)
	end

	BindBuildScript(holder, "OnSizeChanged", function(self)
		-- Match the neighboring checkbox column.
		local checkboxWidth = BFL.IsClassic and 26 or 30
		local offset = CHECKBOX_X_OFFSET + (COLOR_SWATCH_BUTTON_SIZE - checkboxWidth) / 2
		colorButton:ClearAllPoints()
		colorButton:SetPoint("RIGHT", self, "RIGHT", offset, 0)
		AnchorLabel()
	end)

	-- Trigger initial layout
	if holder:GetWidth() > 0 then
		holder:GetScript("OnSizeChanged")(holder, holder:GetWidth(), holder:GetHeight())
	end

	BindColorSwatch(holder, colorButton, initialColor, callback, opts, resetButton, AnchorLabel)
	holder.colorButton = colorButton
	return holder
end

-- A group row uses the same picker directly on its button, without a separate label or reset button.
function BindColorSwatch(holder, colorButton, initialColor, callback, opts, resetButton, anchorLabel)
	colorButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local colorBorder = BuildRegion("CreateColorPicker.colorBorder", colorButton, "Texture", nil, "BACKGROUND")
	if holder == colorButton then
		-- Keep fully transparent backgrounds visible as a target.
		colorBorder:SetPoint("TOPLEFT", 2, -2)
		colorBorder:SetPoint("BOTTOMRIGHT", -2, 2)
		colorBorder:SetColorTexture(1, 1, 1, 0.18)
	else
		colorBorder:SetAllPoints(colorButton)
		colorBorder:SetColorTexture(0, 0, 0, 0)
	end

	-- A skin can add a child backdrop to the button. Put the theme sample
	-- above that child and let the button keep all mouse input.
	local swatchParent = colorButton
	if opts.automaticColor then
		swatchParent = BuildFrame("CreateColorPicker.themeSample", "Frame", nil, colorButton)
		swatchParent:SetAllPoints(colorButton)
		swatchParent:EnableMouse(false)
	end
	local colorSwatch = BuildRegion("CreateColorPicker.colorSwatch", swatchParent, "Texture", nil, "ARTWORK")
	if opts.actionText then
		colorSwatch:SetSize(14, 14)
		colorSwatch:SetPoint("RIGHT", colorButton, "RIGHT", -8, 0)
	else
		colorSwatch:SetPoint("TOPLEFT", colorButton, "TOPLEFT", 3, -3)
		colorSwatch:SetPoint("BOTTOMRIGHT", colorButton, "BOTTOMRIGHT", -3, 3)
	end

	local automaticMark
	if (resetButton or opts.automaticText) and not opts.automaticColor then
		automaticMark = BuildRegion("CreateColorPicker.automaticMark", colorButton, "Texture", nil, "OVERLAY")
		automaticMark:SetSize(10, 2)
		automaticMark:SetPoint("CENTER", colorSwatch, "CENTER")
		automaticMark:SetColorTexture(0.65, 0.65, 0.65, 1)
	end

	-- Highlight
	-- Removed by user request to prevent color distortion
	-- colorButton:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")

	-- Tooltip
	BindBuildScript(colorButton, "OnEnter", function(self)
		BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
		BFL_Tooltip:SetText(opts.tooltipTitle or L.SETTINGS_FONT_COLOR or "Font Color", GetAccentColor(1, 0.82, 0, 1))
		BFL_Tooltip:AddLine(opts.tooltipDesc or L.TOOLTIP_GROUP_COLOR_DESC or "Click to change color", 1, 1, 1, true)
		if holder.currentColor == nil and opts.automaticText then
			BFL_Tooltip:AddLine(opts.automaticText)
		elseif opts.resetCallback and (opts.resetTooltip or not opts.automaticText) then
			BFL_Tooltip:AddLine(opts.resetTooltip or "Right-click to reset", 0.75, 0.75, 0.75, true)
		end
		BFL_Tooltip:Show()
	end)
	BindBuildScript(colorButton, "OnLeave", function()
		BFL_Tooltip:Hide()
	end)

	-- The displayed fallback is not a user override. Reset and Cancel must
	-- leave the picker linked to the active theme.
	holder.RefreshAutomaticColor = nil
	if opts.automaticColor then
		function holder:RefreshAutomaticColor()
			if self.currentColor then return end
			local r, g, b, texture = opts.automaticColor()
			if texture then colorSwatch:SetTexture(texture)
			else colorSwatch:SetColorTexture(r, g, b, 1) end
		end
	end

	function holder:SetColor(r, g, b, a)
		if r == nil and (automaticMark or opts.automaticColor) then
			holder.currentColor = nil
			if opts.automaticColor then
				holder:RefreshAutomaticColor()
			else
				colorSwatch:SetColorTexture(0.12, 0.12, 0.12, 1)
				automaticMark:Show()
			end
			if resetButton then
				resetButton:Disable()
				if opts.actionText then resetButton:Hide() end
			end
		else
			holder.currentColor = { r = r, g = g, b = b, a = a or 1 }
			colorSwatch:SetColorTexture(r, g, b, a or 1)
			if automaticMark then automaticMark:Hide() end
			if resetButton then
				resetButton:Enable()
				resetButton:Show()
			end
		end
		if anchorLabel then anchorLabel() end
	end

	if not initialColor and (automaticMark or opts.automaticColor) then
		holder:SetColor()
	else
		holder:SetColor(
			initialColor and initialColor.r or 1,
			initialColor and initialColor.g or 1,
			initialColor and initialColor.b or 1,
			initialColor and initialColor.a or 1
		)
	end

	BindBuildScript(colorButton, "OnClick", function(_, buttonName)
		if buttonName == "RightButton" and opts.resetCallback then
			opts.resetCallback(holder)
			return
		end

		local color = holder.currentColor
		local r, g, b, a = 1, 1, 1, 1
		if color then r, g, b, a = color.r, color.g, color.b, color.a
		elseif opts.automaticColor then r, g, b = opts.automaticColor() end

		if BFL.ShowColorPicker then
			local pickerAlpha = a
			if opts.opaque then pickerAlpha = nil end
			if opts.captureCallbacks then
				local changed, restore = opts.captureCallbacks(r, g, b, a)
				-- Blizzard can fire the swatch callback while setting the opening color.
				local opening = true
				BFL.ShowColorPicker(r, g, b, pickerAlpha, function(...)
					if not opening then changed(...) end
				end, restore)
				opening = false
				return
			end
			BFL.ShowColorPicker(r, g, b, pickerAlpha, function(nr, ng, nb, na)
				holder:SetColor(nr, ng, nb, na)
				if callback then
					callback(nr, ng, nb, na)
				end
			end, function(pr, pg, pb, pa)
				holder:SetColor(pr, pg, pb, pa)
				if callback then
					callback(pr, pg, pb, pa)
				end
			end)
		end
	end)
end

-- ========================================
-- SLIDER WITH COLOR PICKER (Combined Row)
-- ========================================
function Components:CreateSliderWithColorPicker(
	parent,
	labelText,
	min,
	max,
	initialValue,
	formatter,
	sliderCallback,
	initialColor,
	colorCallback
)
	local holder = BuildFrame("CreateSliderWithColorPicker.holder", "Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder:SetHeight(COMPONENT_HEIGHT)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Label
	holder.Label = BuildRegion("CreateSliderWithColorPicker.holder.Label", holder, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
	holder.Label:SetJustifyH("LEFT")
	holder.Label:SetText(labelText)

	-- Color Button (Right aligned)
	local colorButton = BuildFrame("CreateSliderWithColorPicker.colorButton", "Button", nil, holder)
	colorButton:SetSize(COLOR_SWATCH_BUTTON_SIZE, COLOR_SWATCH_BUTTON_SIZE)

	local colorBorder = BuildRegion("CreateSliderWithColorPicker.colorBorder", colorButton, "Texture", nil, "BACKGROUND")
	colorBorder:SetAllPoints(colorButton)
	colorBorder:SetColorTexture(0, 0, 0, 0)

	local colorSwatch = BuildRegion("CreateSliderWithColorPicker.colorSwatch", colorButton, "Texture", nil, "ARTWORK")
	colorSwatch:SetPoint("TOPLEFT", colorButton, "TOPLEFT", 3, -3)
	colorSwatch:SetPoint("BOTTOMRIGHT", colorButton, "BOTTOMRIGHT", -3, 3)

	-- Highlight
	-- Removed by user request to prevent color distortion
	-- colorButton:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")

	-- Tooltip
	BindBuildScript(colorButton, "OnEnter", function(self)
		BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
		BFL_Tooltip:SetText(L.SETTINGS_FONT_COLOR or "Font Color", GetAccentColor(1, 0.82, 0, 1))
		BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC or "Click to change color", 1, 1, 1, true)
		BFL_Tooltip:Show()
	end)
	BindBuildScript(colorButton, "OnLeave", function()
		BFL_Tooltip:Hide()
	end)

	-- Color Logic
	holder.currentColor = initialColor or { r = 1, g = 1, b = 1, a = 1 }
	colorSwatch:SetColorTexture(
		holder.currentColor.r,
		holder.currentColor.g,
		holder.currentColor.b,
		holder.currentColor.a or 1
	)

	BindBuildScript(colorButton, "OnClick", function()
		local r, g, b, a =
			holder.currentColor.r, holder.currentColor.g, holder.currentColor.b, holder.currentColor.a or 1

		if BFL.ShowColorPicker then
			BFL.ShowColorPicker(r, g, b, a, function(nr, ng, nb, na)
				holder.currentColor = { r = nr, g = ng, b = nb, a = na }
				colorSwatch:SetColorTexture(nr, ng, nb, na)
				if colorCallback then
					colorCallback(nr, ng, nb, na)
				end
			end, function(pr, pg, pb, pa)
				holder.currentColor = { r = pr, g = pg, b = pb, a = pa }
				colorSwatch:SetColorTexture(pr, pg, pb, pa)
				if colorCallback then
					colorCallback(pr, pg, pb, pa)
				end
			end)
		end
	end)

	-- Slider (Left of Color Button)
	holder.Slider = BuildFrame("CreateSliderWithColorPicker.holder.Slider", "Slider", nil, holder, "MinimalSliderWithSteppersTemplate")
	holder.Slider:SetHeight(SLIDER_HEIGHT)
	LayoutStepperSlider(holder.Slider)

	-- Value Label (Centered in gap)
	holder.ValueLabel = BuildRegion("CreateSliderWithColorPicker.holder.ValueLabel", holder, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
	holder.ValueLabel:SetJustifyH("CENTER")

	-- Layout Handler
	BindBuildScript(holder, "OnSizeChanged", function(self, width, height)
		-- Color Button hard anchored Right
		colorButton:ClearAllPoints()
		colorButton:SetPoint("RIGHT", 0, 0)

		-- Value Label Left of ColorButton
		holder.ValueLabel:SetWidth(SLIDER_VALUE_WIDTH)
		holder.ValueLabel:ClearAllPoints()
		holder.ValueLabel:SetPoint("RIGHT", colorButton, "LEFT", -5, 0)

		-- Slider Left of ValueLabel
		-- Width: Dynamic (50% max 200 min 150)
		local maxWidth = 200
		local minWidth = 150
		local sliderWidth = math.max(minWidth, math.min(maxWidth, width * 0.4))

		holder.Slider:ClearAllPoints()
		holder.Slider:SetPoint("RIGHT", holder.ValueLabel, "LEFT", -5, 0)
		holder.Slider:SetWidth(sliderWidth)
		LayoutStepperSlider(holder.Slider)

		-- Label fills remaining space
		holder.Label:ClearAllPoints()
		holder.Label:SetPoint("LEFT", 0, 0)
		-- Anchor Label Right to Slider Left
		holder.Label:SetPoint("RIGHT", holder.Slider, "LEFT", -CONTROL_GAP, 0)
	end)

	-- Trigger Layout
	-- Force initial width on slider in case layout trigger fails (default to minWidth)
	holder.Slider:SetWidth(150)
	LayoutStepperSlider(holder.Slider)

	if holder:GetWidth() > 0 then
		holder:GetScript("OnSizeChanged")(holder, holder:GetWidth(), holder:GetHeight())
	end

	holder.ValueLabel:SetText(formatter(initialValue))
	BindSlider(holder, initialValue, min, max, function(value)
		sliderCallback(value)
		holder.ValueLabel:SetText(formatter(value))
	end)

	function holder:SetValue(value)
		holder.Slider:SetValue(value)
		holder.ValueLabel:SetText(formatter(value))
	end

	function holder:GetValue()
		return holder.Slider:GetValue()
	end

	function holder:SetStep(step)
		-- Block callback to prevent unwanted updates during re-init
		holder.isUpdatingStep = true

		-- The first Init uses a coarse temporary step count, so fractional defaults can snap to min/max.
		local currentVal = holder.Slider:GetValue()
		if holder.Slider.stepSize == nil or currentVal == nil then
			currentVal = initialValue
		end

		-- Re-Initialize with correct step count to fix buttons and drag snapping
		local steps = (max - min) / step
		holder.Slider:Init(currentVal, min, max, steps, {})

		if holder.Slider.SetValueStep then
			holder.Slider:SetValueStep(step)
		end
		if holder.Slider.SetObeyStepOnDrag then
			holder.Slider:SetObeyStepOnDrag(true)
		end
		-- Fix for MinimalSliderWithSteppersMixin buttons and internal logic
		holder.Slider.stepSize = step

		-- Restore callback processing
		holder.isUpdatingStep = false
	end

	holder.colorButton = colorButton

	return holder
end

-- ========================================
-- LIST ITEM (With Drag Handle for reordering)
-- ========================================
function Components:CreateListItem(
	parent,
	itemText,
	orderIndex,
	onDragStart,
	onDragStop,
	onRename,
	onColor,
	onDelete,
	onCountColor,
	onArrowColor,
	initialColors,
	orderOptions
)
	local function ResolveAlpha(color, defaultAlpha)
		if not color then
			return defaultAlpha
		end

		local a = color.a
		if a == nil then
			return defaultAlpha
		end

		return a
	end

	-- Use a Button for better click/drag handling
	-- Section, member and broker rows expose different native children.
	local role = "list:" .. (orderOptions and (orderOptions.section and "section" or "group") or "broker")
	for index, present in ipairs({ onDragStart ~= nil, onRename ~= nil, onColor ~= nil, onDelete ~= nil,
		onCountColor ~= nil, onArrowColor ~= nil }) do
		if present then role = role .. index end
	end
	local holder = BuildFrame(role, "Button", nil, parent)
	local review = BFL:GetModule("LegacySettingsReview")
	local modernReview = review and review.active and self:GetActionButtonTemplate() == "SharedButtonTemplate"
	holder:SetHeight(modernReview and 34 or 40)
	-- Use negative padding to maximize width further
	holder:SetPoint("LEFT", -2, 0)
	holder:SetPoint("RIGHT", 5, 0)

	local dragControl = holder
	if orderOptions then
		holder.BFL_SuppressSettingHover = true
		holder.BFL_GroupOrderAtlas = orderOptions.section and "common-button-list-collapseExpand" or "friends-card-default"
		dragControl = BuildFrame("CreateListItem.dragControl", "Button", nil, holder)
		dragControl:SetSize(22, 24)
		dragControl:SetPoint("LEFT", 1, 0)
		dragControl.BFL_SkipSkin = true
		dragControl.BFL_DarkNoButtonChrome = true
		dragControl:SetNormalTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\move")
		local icon = dragControl:GetNormalTexture()
		icon:ClearAllPoints()
		icon:SetPoint("CENTER")
		icon:SetSize(15, 15)
		dragControl:SetShown(onDragStart ~= nil)
	end

	-- Drag Scripts
	if onDragStart and onDragStop then
		dragControl:RegisterForDrag("LeftButton")
		BindBuildScript(dragControl, "OnDragStart", function()
			local self = holder
			holder.BFL_Dragging = true
			-- Init Ghost
			local ghost = BFL:GetDragGhost()
			local accentR, accentG, accentB = GetAccentColor(1, 0.82, 0)
			ghost.text:SetText(itemText)
			if orderOptions then
				if ghost.BFLFriendTabIcon then ghost.BFLFriendTabIcon:Hide() end
				ghost.text:ClearAllPoints()
				ghost.text:SetPoint("CENTER", 3, 0)
			end

			-- Calculate width based on text length + padding
			local width = ghost.text:GetStringWidth() + 50
			ghost:SetSize(width, self:GetHeight())

			-- Reset Text Color to Gold (Precludes residue from other drags like RaidFrames)
			ghost.text:SetTextColor(accentR, accentG, accentB)

			-- Apply Color to Stripe
			if initialColors and initialColors.fallback then
				ghost.stripe:SetColorTexture(
					initialColors.fallback.r,
					initialColors.fallback.g,
					initialColors.fallback.b
				)
			else
				ghost.stripe:SetColorTexture(accentR, accentG, accentB) -- Default Gold
			end

			local function PositionGhost(frame)
				local x, y = GetCursorPosition()
				local scale = UIParent:GetEffectiveScale()
				frame:ClearAllPoints()
				if orderOptions then
					frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 14, y / scale - 9)
				else
					frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
				end
			end
			PositionGhost(ghost)
			ghost:Show()
			self:SetAlpha(orderOptions and 0.42 or 0)
			ghost:SetScript("OnUpdate", PositionGhost)

			-- Call external handler (logic)
			onDragStart(self)
		end)

		local function StopDrag()
			holder.BFL_Dragging = nil
			-- Hide Ghost
			local ghost = BFL:GetDragGhost()
			ghost:Hide()
			ghost:SetScript("OnUpdate", nil)
			ghost:ClearAllPoints()

			-- Restore original
			holder:SetAlpha(1.0)
		end
		BindBuildScript(dragControl, "OnDragStop", function()
			if not holder.BFL_Dragging then return end
			StopDrag()
			onDragStop(holder)
		end)
		if orderOptions then
			BindBuildScript(holder, "OnHide", function()
				if not holder.BFL_Dragging then return end
				StopDrag()
				orderOptions.cancel(holder)
			end)
		end
	end

	-- Background
	holder.bg = BuildRegion("CreateListItem.holder.bg", holder, "Texture", nil, "BACKGROUND")
	holder.bg:SetAllPoints()
	if onColor or orderOptions then
		function holder:SetGroupOrderHighlight(highlighted)
			if modernReview then
				self.bg:SetColorTexture(1, 1, 1, highlighted and 0.13 or 0.035)
			elseif highlighted then
				self.bg:SetColorTexture(0.3, 0.3, 0.3, 0.7)
			else
				self.bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)
			end
		end
		holder:SetGroupOrderHighlight(false)
	elseif modernReview then
		BFL.SetTextureOrAtlas(holder.bg, "friends-frame-infobg")
		holder.bg:SetAlpha(0.65)
	else
		holder.bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)
	end

	-- Drag Handle (:::)
	holder.dragHandle = BuildRegion("CreateListItem.holder.dragHandle", holder, "FontString", nil, "OVERLAY", "BetterFriendlistFontNormal")
	holder.dragHandle:SetPoint("LEFT", 5, 0)
	holder.dragHandle:SetText(":::")
	holder.dragHandle:SetTextColor(0.5, 0.5, 0.5)
	if orderOptions then holder.dragHandle:Hide() end

	-- Order number
	holder.orderText = BuildRegion("CreateListItem.holder.orderText", holder, "FontString", nil, "OVERLAY", "BetterFriendlistFontNormal")
	holder.orderText:SetPoint("LEFT", holder.dragHandle, "RIGHT", 5, 0)
	holder.orderText:SetWidth(26) -- Reserve space for up to 3 digits
	holder.orderText:SetJustifyH("RIGHT")
	holder.orderText:SetText(orderIndex)
	holder.orderText:SetTextColor(0.7, 0.7, 0.7)

	-- Item text
	holder.nameText = BuildRegion("CreateListItem.holder.nameText", holder, "FontString", nil, "OVERLAY", "BetterFriendlistFontNormal")
	holder.nameText:SetPoint("LEFT", holder.orderText, "RIGHT", 10, 0)
	holder.nameText:SetJustifyH("LEFT")
	holder.nameText:SetText(itemText)
	if modernReview then
		holder.nameText:SetFontObject(BetterFriendlistFontHighlight)
	else
		holder.nameText:SetTextColor(GetAccentColor(1, 0.82, 0, 1))
	end

	local rightOffset = -10

	-- Delete button (optional)
	if onDelete then
		holder.deleteButton = BuildFrame("CreateListItem.holder.deleteButton", "Button", nil, holder, self:GetActionButtonTemplate())
		holder.deleteButton.BFL_GroupOrderAction = true
		holder.deleteButton:SetSize(28, 28)
		holder.deleteButton:SetPoint("RIGHT", rightOffset, 0)

		local texturePath = "Interface\\AddOns\\BetterFriendlist\\Icons\\trash-2"

		-- Create 8 shadows for outline effect to match Group Arrow style
		for x = -1, 1 do
			for y = -1, 1 do
				if not (x == 0 and y == 0) then
					local shadow = BuildRegion("CreateListItem.shadow", holder.deleteButton, "Texture", nil, "ARTWORK")
					shadow:SetSize(18, 18)
					shadow:SetPoint("CENTER", x, y)
					shadow:SetTexture(texturePath)
					shadow:SetDesaturated(true)
					shadow:SetVertexColor(0, 0, 0, 1)
				end
			end
		end

		-- Icon texture
		local deleteIcon = BuildRegion("CreateListItem.deleteIcon", holder.deleteButton, "Texture", nil, "OVERLAY")
		deleteIcon:SetSize(18, 18)
		deleteIcon:SetPoint("CENTER")
		deleteIcon:SetTexture(texturePath)
		deleteIcon:SetVertexColor(GetAccentColor(1, 0.82, 0, 1))
		holder.deleteButton.icon = deleteIcon

		BindBuildScript(holder.deleteButton, "OnClick", function()
			if onDelete then
				onDelete()
			end
		end)
		BindBuildScript(holder.deleteButton, "OnEnter", function(self)
			if not orderOptions then self.icon:SetVertexColor(1, 1, 1) end
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.SETTINGS_DELETE_GROUP or "Delete Group", 1, 0.1, 0.1)
			BFL_Tooltip:AddLine(L.SETTINGS_DELETE_GROUP_DESC or "Delete this custom group", 0.8, 0.8, 0.8, true)
			BFL_Tooltip:Show()
		end)
		BindBuildScript(holder.deleteButton, "OnLeave", function(self)
			if not orderOptions then self.icon:SetVertexColor(GetAccentColor(1, 0.82, 0, 1)) end
			BFL_Tooltip:Hide()
		end)
	end

	-- Reserve space to keep alignment with rows that have a delete button
	rightOffset = rightOffset - 30

	-- Rename button (optional)
	if onRename then
		holder.renameButton = BuildFrame("CreateListItem.holder.renameButton", "Button", nil, holder, self:GetActionButtonTemplate())
		holder.renameButton.BFL_GroupOrderAction = true
		holder.renameButton:SetSize(28, 28)
		holder.renameButton:SetPoint("RIGHT", rightOffset, 0)
		rightOffset = rightOffset - 35 -- Extra gap

		local texturePath = "Interface\\AddOns\\BetterFriendlist\\Icons\\edit"

		-- Create 8 shadows for outline effect to match Group Arrow style
		for x = -1, 1 do
			for y = -1, 1 do
				if not (x == 0 and y == 0) then
					local shadow = BuildRegion("CreateListItem.shadow", holder.renameButton, "Texture", nil, "ARTWORK")
					shadow:SetSize(18, 18)
					shadow:SetPoint("CENTER", x, y)
					shadow:SetTexture(texturePath)
					shadow:SetDesaturated(true)
					shadow:SetVertexColor(0, 0, 0, 1)
				end
			end
		end

		-- Icon texture
		local renameIcon = BuildRegion("CreateListItem.renameIcon", holder.renameButton, "Texture", nil, "OVERLAY")
		renameIcon:SetSize(18, 18)
		renameIcon:SetPoint("CENTER")
		renameIcon:SetTexture(texturePath)
		renameIcon:SetVertexColor(GetAccentColor(1, 0.82, 0, 1))
		holder.renameButton.icon = renameIcon

		BindBuildScript(holder.renameButton, "OnClick", function()
			if onRename then
				onRename()
			end
		end)
		BindBuildScript(holder.renameButton, "OnEnter", function(self)
			if not orderOptions then self.icon:SetVertexColor(1, 1, 1) end
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.SETTINGS_RENAME_GROUP or "Rename", 1, 1, 1)
			BFL_Tooltip:AddLine(L.TOOLTIP_RENAME_DESC or "Rename this group", 0.8, 0.8, 0.8, true)
			BFL_Tooltip:Show()
		end)
		BindBuildScript(holder.renameButton, "OnLeave", function(self)
			if not orderOptions then self.icon:SetVertexColor(GetAccentColor(1, 0.82, 0, 1)) end
			BFL_Tooltip:Hide()
		end)
	end

	if orderOptions and orderOptions.backgroundPicker then
		local button = BuildFrame("CreateListItem.backgroundColorButton", "Button", nil, holder)
		button.BFL_DarkNoButtonChrome = true
		button:SetSize(28, 28)
		button:SetPoint("RIGHT", rightOffset, 0)
		rightOffset = rightOffset - 35
		BindColorSwatch(button, button, initialColors.background, nil, orderOptions.backgroundPicker)
		holder.backgroundColorButton = button
	end

	-- Arrow Color Button
	if onArrowColor then
		holder.arrowColorButton = BuildFrame("CreateListItem.holder.arrowColorButton", "Button", nil, holder)
		holder.arrowColorButton.BFL_DarkNoButtonChrome = true
		holder.arrowColorButton:SetSize(28, 28)
		holder.arrowColorButton:SetPoint("RIGHT", rightOffset, 0)
		rightOffset = rightOffset - 35

		holder.arrowColorBorder = BuildRegion("CreateListItem.holder.arrowColorBorder", holder.arrowColorButton, "Texture", nil, "BACKGROUND")
		holder.arrowColorBorder:SetAllPoints(holder.arrowColorButton)
		holder.arrowColorBorder:SetColorTexture(0, 0, 0, 0)

		holder.arrowColorSwatch = BuildRegion("CreateListItem.holder.arrowColorSwatch", holder.arrowColorButton, "Texture", nil, "ARTWORK")
		holder.arrowColorSwatch:SetPoint("TOPLEFT", holder.arrowColorButton, "TOPLEFT", 3, -3)
		holder.arrowColorSwatch:SetPoint("BOTTOMRIGHT", holder.arrowColorButton, "BOTTOMRIGHT", -3, 3)
		if initialColors and initialColors.arrow then
			local arrowAlpha = ResolveAlpha(initialColors.arrow, 1)
			holder.arrowColorSwatch:SetColorTexture(
				initialColors.arrow.r,
				initialColors.arrow.g,
				initialColors.arrow.b,
				arrowAlpha
			)
		elseif initialColors and initialColors.fallback then
			local fallbackAlpha = ResolveAlpha(initialColors.fallback, 1)
			holder.arrowColorSwatch:SetColorTexture(
				initialColors.fallback.r,
				initialColors.fallback.g,
				initialColors.fallback.b,
				fallbackAlpha
			)
		else
			holder.arrowColorSwatch:SetColorTexture(0.5, 0.5, 0.5, 0.5) -- Grey for "Inherited/None"
		end

		-- Removed highlight to prevent color distortion
		-- holder.arrowColorButton:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		holder.arrowColorButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		BindBuildScript(holder.arrowColorButton, "OnClick", function(self, button)
			if button == "RightButton" then
				-- Reset to nil (Inherit)
				if onArrowColor then
					onArrowColor(holder.arrowColorSwatch, true)
				end
			else
				if onArrowColor then
					onArrowColor(holder.arrowColorSwatch)
				end
			end
		end)
		BindBuildScript(holder.arrowColorButton, "OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.SETTINGS_GROUP_ARROW_COLOR or "Arrow Color", GetAccentColor(1, 0.82, 0, 1))
			BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC or "Click to change color", 1, 1, 1, true)
			BFL_Tooltip:AddLine(L.TOOLTIP_RIGHT_CLICK_INHERIT or "Right-click to inherit from Group", 0.6, 0.6, 0.6)
			BFL_Tooltip:Show()
		end)
		BindBuildScript(holder.arrowColorButton, "OnLeave", function()
			BFL_Tooltip:Hide()
		end)

		-- Small Icon overlay to indicate function
		-- Multiple shadows in 8 directions to simulate a full OUTLINE effect

		-- Helper to create a shadow texture
		local function CreateShadow(x, y)
			local shadow = BuildRegion("CreateListItem.shadow", holder.arrowColorButton, "Texture", nil, "OVERLAY")
			shadow:SetSize(12, 12)
			shadow:SetPoint("CENTER", x, y)
			shadow:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\arrow-down")
			shadow:SetDesaturated(true) -- Ensure no color bleed from original texture
			shadow:SetVertexColor(0, 0, 0, 1)
			return shadow
		end

		-- Create shadows in all 8 directions + directly behind for thickness
		CreateShadow(1, 0)
		CreateShadow(-1, 0)
		CreateShadow(0, 1)
		CreateShadow(0, -1)
		CreateShadow(1, 1)
		CreateShadow(1, -1)
		CreateShadow(-1, 1)
		CreateShadow(-1, -1)

		local icon = BuildRegion("CreateListItem.icon", holder.arrowColorButton, "Texture", nil, "OVERLAY", nil, 7) -- Draw on top of all shadows (subLevel > 0)
		icon:SetSize(12, 12)
		icon:SetPoint("CENTER")

		-- Use flat icon for clean white look
		icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\arrow-down")
		icon:SetDesaturated(true) -- Remove original color (e.g. yellow) to allow pure white
		icon:SetVertexColor(1, 1, 1)
	end

	-- Count Color Button (New)
	if onCountColor then
		holder.countColorButton = BuildFrame("CreateListItem.holder.countColorButton", "Button", nil, holder)
		holder.countColorButton.BFL_DarkNoButtonChrome = true
		holder.countColorButton:SetSize(28, 28)
		holder.countColorButton:SetPoint("RIGHT", rightOffset, 0)
		rightOffset = rightOffset - 35 -- Gap

		holder.countColorBorder = BuildRegion("CreateListItem.holder.countColorBorder", holder.countColorButton, "Texture", nil, "BACKGROUND")
		holder.countColorBorder:SetAllPoints(holder.countColorButton)
		holder.countColorBorder:SetColorTexture(0, 0, 0, 0)

		holder.countColorSwatch = BuildRegion("CreateListItem.holder.countColorSwatch", holder.countColorButton, "Texture", nil, "ARTWORK")
		holder.countColorSwatch:SetPoint("TOPLEFT", holder.countColorButton, "TOPLEFT", 3, -3)
		holder.countColorSwatch:SetPoint("BOTTOMRIGHT", holder.countColorButton, "BOTTOMRIGHT", -3, 3)
		if initialColors and initialColors.count then
			local countAlpha = ResolveAlpha(initialColors.count, 1)
			holder.countColorSwatch:SetColorTexture(
				initialColors.count.r,
				initialColors.count.g,
				initialColors.count.b,
				countAlpha
			)
		elseif initialColors and initialColors.fallback then
			local fallbackAlpha = ResolveAlpha(initialColors.fallback, 1)
			holder.countColorSwatch:SetColorTexture(
				initialColors.fallback.r,
				initialColors.fallback.g,
				initialColors.fallback.b,
				fallbackAlpha
			)
		else
			holder.countColorSwatch:SetColorTexture(0.5, 0.5, 0.5, 0.5)
		end

		-- Removed highlight to prevent color distortion
		-- holder.countColorButton:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		holder.countColorButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		BindBuildScript(holder.countColorButton, "OnClick", function(self, button)
			if button == "RightButton" then
				-- Reset to nil (Inherit)
				if onCountColor then
					onCountColor(holder.countColorSwatch, true)
				end
			else
				if onCountColor then
					onCountColor(holder.countColorSwatch)
				end
			end
		end)
		BindBuildScript(holder.countColorButton, "OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.SETTINGS_GROUP_COUNT_COLOR or "Count Color", GetAccentColor(1, 0.82, 0, 1))
			BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC or "Click to change color", 1, 1, 1, true)
			BFL_Tooltip:AddLine(L.TOOLTIP_RIGHT_CLICK_INHERIT or "Right-click to inherit from Group", 0.6, 0.6, 0.6)
			BFL_Tooltip:Show()
		end)
		BindBuildScript(holder.countColorButton, "OnLeave", function()
			BFL_Tooltip:Hide()
		end)

		-- Text overlay "123"
		local text = BuildRegion("CreateListItem.text", holder.countColorButton, "FontString", nil, "OVERLAY", "GameFontNormalSmall")
		-- Compensate for the visible glyphs sitting left of the font's measured center.
		text:SetPoint("CENTER", holder.countColorSwatch, "CENTER", 0.5, 0)
		text:SetJustifyH("CENTER")
		text:SetJustifyV("MIDDLE")
		text:SetWordWrap(false)
		text:SetText("123")

		-- Use White text with Outline for universal readability on any color background
		local font, size, flags = text:GetFont()
		SafeSetFont(text, font, size, GetResolvedFontFlags("OUTLINE"))
		text:SetTextColor(1, 1, 1)
	end

	if onColor then
		-- Color button (Main Group Color)
		holder.colorButton = BuildFrame("CreateListItem.holder.colorButton", "Button", nil, holder)
		holder.colorButton.BFL_DarkNoButtonChrome = true
		holder.colorButton:SetSize(28, 28)
		holder.colorButton:SetPoint("RIGHT", rightOffset, 0)
		rightOffset = rightOffset - 35

		holder.colorBorder = BuildRegion("CreateListItem.holder.colorBorder", holder.colorButton, "Texture", nil, "BACKGROUND")
		holder.colorBorder:SetAllPoints(holder.colorButton)
		holder.colorBorder:SetColorTexture(0, 0, 0, 0)

		holder.colorSwatch = BuildRegion("CreateListItem.holder.colorSwatch", holder.colorButton, "Texture", nil, "ARTWORK")
		holder.colorSwatch:SetPoint("TOPLEFT", holder.colorButton, "TOPLEFT", 3, -3)
		holder.colorSwatch:SetPoint("BOTTOMRIGHT", holder.colorButton, "BOTTOMRIGHT", -3, 3)
		holder.colorSwatch:SetColorTexture(1, 0.82, 0)

		-- Removed highlight to prevent color distortion
		-- holder.colorButton:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		BindBuildScript(holder.colorButton, "OnClick", function()
			if onColor then
				onColor(holder.colorSwatch)
			end
		end)
		BindBuildScript(holder.colorButton, "OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.SETTINGS_GROUP_COLOR or "Group Color", GetAccentColor(1, 0.82, 0, 1))
			BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC or "Click to change color", 1, 1, 1, true)
			BFL_Tooltip:Show()
		end)
		BindBuildScript(holder.colorButton, "OnLeave", function()
			BFL_Tooltip:Hide()
		end)

		-- Text overlay "Abc" (Group Name)
		local nameIcon = BuildRegion("CreateListItem.nameIcon", holder.colorButton, "FontString", nil, "OVERLAY", "GameFontNormalSmall")
		nameIcon:SetPoint("CENTER", holder.colorSwatch, "CENTER", 1.5, 0)
		nameIcon:SetJustifyH("CENTER")
		nameIcon:SetJustifyV("MIDDLE")
		nameIcon:SetWordWrap(false)
		nameIcon:SetText("Abc")

		-- Leave room for the outline and remove the inherited offset shadow.
		local font, size = nameIcon:GetFont()
		SafeSetFont(nameIcon, font, size - 1, GetResolvedFontFlags("OUTLINE"))
		nameIcon:SetShadowColor(0, 0, 0, 0)
		nameIcon:SetTextColor(1, 1, 1)
	end

	-- Store order index
	holder.orderIndex = orderIndex

	-- Function to update order display
	function holder:SetOrderIndex(newIndex)
		holder.orderIndex = newIndex
		holder.orderText:SetText(newIndex)
	end

	if orderOptions then
		holder:DisableDrawLayer("HIGHLIGHT")
		for _, button in pairs({ dragControl, holder.colorButton, holder.countColorButton,
			holder.arrowColorButton, holder.backgroundColorButton, holder.renameButton, holder.deleteButton }) do
			button.BFL_SuppressSettingHover = true
			button:DisableDrawLayer("HIGHLIGHT")
		end
		holder.orderText:ClearAllPoints()
		holder.orderText:SetPoint("LEFT", holder, "LEFT", 23, 0)
		holder.nameText:ClearAllPoints()
		holder.nameText:SetJustifyH("LEFT")
		holder.nameText:SetWordWrap(false)
		if orderOptions.section then
			holder.BFL_DarkNoButtonChrome = true
			holder:SetHeight(30)
			holder.orderText:Hide()
			holder.bg:Hide()
			holder.nameText:SetPoint("LEFT", holder, "LEFT", 28, 0)
			holder.nameText:SetPoint("RIGHT", holder, "RIGHT", -10, 0)
			holder.nameText:SetTextColor(GetAccentColor(1, 0.82, 0))
			local line = BuildRegion("CreateListItem.line", holder, "Texture", nil, "BACKGROUND")
			line:SetPoint("BOTTOMLEFT", 26, 2)
			line:SetPoint("BOTTOMRIGHT", -7, 2)
			line:SetHeight(1)
			line:SetColorTexture(1, 1, 1, 0.24)
		else
			local profile = orderOptions.tagProfile
			if profile or orderOptions.ruleset then
				-- Keep the configured artwork above the row chrome in every skin.
				local iconFrame = BuildFrame("CreateListItem.iconFrame", "Frame", nil, holder)
				iconFrame:SetSize(16, 16)
				iconFrame:SetPoint("LEFT", holder.orderText, "RIGHT", 7, 0)
				iconFrame:SetFrameLevel(holder:GetFrameLevel() + 2)
				iconFrame.BFL_SkipSkin = true
				iconFrame.BFL_DarkManagedSubtree = true
				local icon = BuildRegion("CreateListItem.icon", iconFrame, "Texture", nil, "OVERLAY")
				icon:SetAllPoints()
				if orderOptions.ruleset then
					BFL:GetModule("FriendsList"):SetForeverGroupIcon(icon, 16)
				else
					iconFrame:SetShown(profile.iconMode ~= "none" and BFL.ApplyIconProfile
						and BFL.ApplyIconProfile(icon, profile) == true)
				end
			end
			-- Give the name and group type the full space before the four swatches.
			holder.nameText:SetPoint("LEFT", holder.orderText, "RIGHT", 29, 6)
			local typeLabel = BuildRegion("CreateListItem.typeLabel", holder, "FontString", nil, "OVERLAY", "BetterFriendlistFontDisableSmall")
			typeLabel:SetPoint("TOPLEFT", holder.nameText, "BOTTOMLEFT", 0, -1)
			typeLabel:SetPoint("TOPRIGHT", holder.nameText, "BOTTOMRIGHT", 0, -1)
			typeLabel:SetJustifyH("LEFT")
			typeLabel:SetWordWrap(false)
			typeLabel:SetText(orderOptions.typeLabel)
			function holder:LayoutGroupOrderBadge(width)
				local first = self.colorButton or self.backgroundColorButton
				if width > 0 then self.BFL_NewBadge:SetPoint("RIGHT", first, "LEFT", -3, 0) end
				self.nameText:SetPoint("RIGHT", first, "LEFT", -8 - width, 6)
			end
			holder:LayoutGroupOrderBadge(0)
		end
	elseif modernReview then
		local rightControl = holder.colorButton or holder.renameButton
		if rightControl then
			holder.nameText:SetPoint("RIGHT", rightControl, "LEFT", -8, 0)
		else
			holder.nameText:SetPoint("RIGHT", holder, "RIGHT", -8, 0)
		end
		holder.nameText:SetWordWrap(false)
	end

	return holder
end

-- ========================================
-- DOUBLE CHECKBOX ROW (Two columns, Dynamic)
-- ========================================
function Components:CreateDoubleCheckbox(parent, leftData, rightData)
	local holder = BuildFrame("CreateDoubleCheckbox.holder", "Frame", nil, parent)
	holder.BFL_SearchLabels = { leftData and leftData.label, rightData and rightData.label }
	holder.BFL_SettingSlotCount = 2
	holder.BFL_SettingDescriptions = { leftData and leftData.tooltipDesc, rightData and rightData.tooltipDesc }

	local review = BFL:GetModule("LegacySettingsReview")
	local wrap = review and review.active
	holder:SetHeight(wrap and 33 or COMPONENT_HEIGHT)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	local template = "SettingsCheckboxTemplate"
	if BFL.IsClassic then
		template = "InterfaceOptionsCheckButtonTemplate"
	end

	-- The row owns both labels. Hide the template label without writing to
	-- other font strings that may not have a font yet.
	local leftLabel, leftCheck
	if leftData then
		leftLabel = BuildRegion("CreateDoubleCheckbox.leftLabel", holder, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
		leftLabel:SetJustifyH("LEFT")
		if wrap then leftLabel:SetWordWrap(true) end
		leftLabel:SetText(leftData.label)

		leftCheck = BuildFrame("CreateDoubleCheckbox.leftCheck", "CheckButton", nil, holder, template)
		if leftCheck.Text then leftCheck.Text:Hide() end

		leftCheck:SetChecked(leftData.initialValue)
		if leftData.disabled then leftCheck:Disable() end
		BindBuildScript(leftCheck, "OnClick", function(self)
			if leftData.callback then
				leftData.callback(self:GetChecked())
			end
		end)
		BindBuildScript(leftCheck, "OnEnter", function(self)
			if leftData.tooltipTitle then
				BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
				BFL_Tooltip:SetText(leftData.tooltipTitle, 1, 1, 1)
				if leftData.tooltipDesc then
					BFL_Tooltip:AddLine(leftData.tooltipDesc, 0.8, 0.8, 0.8, true)
				end
				BFL_Tooltip:Show()
			end
		end)
		BindBuildScript(leftCheck, "OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	-- Create Right Pair (Label + Checkbox)
	local rightLabel, rightCheck
	if rightData then
		rightLabel = BuildRegion("CreateDoubleCheckbox.rightLabel", holder, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
		rightLabel:SetJustifyH("LEFT")
		if wrap then rightLabel:SetWordWrap(true) end
		rightLabel:SetText(rightData.label)

		rightCheck = BuildFrame("CreateDoubleCheckbox.rightCheck", "CheckButton", nil, holder, template)
		if rightCheck.Text then rightCheck.Text:Hide() end

		rightCheck:SetChecked(rightData.initialValue)
		BindBuildScript(rightCheck, "OnClick", function(self)
			if rightData.callback then
				rightData.callback(self:GetChecked())
			end
		end)
		BindBuildScript(rightCheck, "OnEnter", function(self)
			if rightData.tooltipTitle then
				BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
				BFL_Tooltip:SetText(rightData.tooltipTitle, 1, 1, 1)
				if rightData.tooltipDesc then
					BFL_Tooltip:AddLine(rightData.tooltipDesc, 0.8, 0.8, 0.8, true)
				end
				BFL_Tooltip:Show()
			end
		end)
		BindBuildScript(rightCheck, "OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	-- The dark skin draws one border for each checkbox in this grid.
	if leftCheck then
		leftCheck.BFL_SettingsGridCheck = true
		leftCheck.BFL_SettingsCheckboxBorderInset = CHECKBOX_X_OFFSET
	end
	if rightCheck then
		rightCheck.BFL_SettingsGridCheck = true
		rightCheck.BFL_SettingsCheckboxBorderInset = CHECKBOX_X_OFFSET
	end
	holder.LeftCheckbox = leftCheck
	holder.RightCheckbox = rightCheck
	holder.BFL_SettingGridLabels = { leftLabel, rightLabel }

	-- Dynamic Resizing Handler
	BindBuildScript(holder, "OnSizeChanged", function(self, width, height)
		local available = width - (self.BFL_ReserveNewColumn and 50 or 0)
		local split = available / 2
		local stack = wrap and leftLabel and rightLabel and
			(leftLabel:GetUnboundedStringWidth() + 46 > split or rightLabel:GetUnboundedStringWidth() + 66 > split)
		self.BFL_StackedChecks = stack
		local line = 33
		if stack then
			local maxWidth = math.max(1, available - 46)
			leftLabel:SetWidth(maxWidth)
			rightLabel:SetWidth(maxWidth)
			line = math.max(line, leftLabel:GetStringHeight() + 6, rightLabel:GetStringHeight() + 6)
		end
		local wanted = stack and line * 2 or wrap and 33 or COMPONENT_HEIGHT
		if height ~= wanted then self:SetHeight(wanted) end
		local offset = stack and line / 2 or 0
		if leftLabel and leftCheck then
			leftCheck:ClearAllPoints()
			if stack then
				leftCheck:SetPoint("RIGHT", self, "RIGHT", CHECKBOX_X_OFFSET, offset)
			else
				leftCheck:SetPoint("RIGHT", self, "LEFT", split + CHECKBOX_X_OFFSET, 0)
			end
			leftLabel:ClearAllPoints()
			leftLabel:SetPoint("LEFT", self, "LEFT", 0, offset)
			leftLabel:SetPoint("RIGHT", leftCheck, "LEFT", -CONTROL_GAP - CHECKBOX_X_OFFSET, 0)
		end
		if rightLabel and rightCheck then
			rightCheck:ClearAllPoints()
			rightCheck:SetPoint("RIGHT", self, "RIGHT", CHECKBOX_X_OFFSET, -offset)
			rightLabel:ClearAllPoints()
			rightLabel:SetPoint("LEFT", self, "LEFT", stack and 0 or split + CONTROL_GAP * 2, -offset)
			rightLabel:SetPoint("RIGHT", rightCheck, "LEFT", -CONTROL_GAP - CHECKBOX_X_OFFSET, 0)
		end
	end)

	-- Trigger initial layout
	if holder:GetWidth() > 0 then
		holder:GetScript("OnSizeChanged")(holder, holder:GetWidth(), holder:GetHeight())
	end

	return holder
end

-- ========================================
-- CHECKBOX + DROPDOWN ROW (Left Checkbox, Right Dropdown)
-- ========================================
function Components:CreateCheckboxDropdown(parent, checkboxData, dropdownData)
	local holder = BuildFrame("CreateCheckboxDropdown.holder", "Frame", nil, parent)
	holder.BFL_SearchLabels = { checkboxData and checkboxData.label, dropdownData and dropdownData.label }
	holder.BFL_SettingSlotCount = 2
	holder.BFL_SettingDescriptions = { checkboxData and checkboxData.tooltipDesc, dropdownData and dropdownData.tooltipDesc }

	holder:SetHeight(COMPONENT_HEIGHT + 8)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	local template = "SettingsCheckboxTemplate"
	if BFL.IsClassic then
		template = "InterfaceOptionsCheckButtonTemplate"
	end

	-- Left: Checkbox + Label
	local leftLabel, leftCheck
	if checkboxData then
		leftLabel = BuildRegion("CreateCheckboxDropdown.leftLabel", holder, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
		leftLabel:SetJustifyH("LEFT")
		leftLabel:SetText(checkboxData.label)

		leftCheck = BuildFrame("CreateCheckboxDropdown.leftCheck", "CheckButton", nil, holder, template)
		leftCheck.BFL_SettingsCheckboxBorderInset = CHECKBOX_X_OFFSET
		if leftCheck.Text then
			leftCheck.Text:SetText("")
		end
		if leftCheck.SetText then
			leftCheck:SetText("")
		end
		local regions = { leftCheck:GetRegions() }
		for _, region in ipairs(regions) do
			if region:GetObjectType() == "FontString" then
				region:SetText("")
			end
		end

		leftCheck:SetChecked(checkboxData.initialValue)
		BindBuildScript(leftCheck, "OnClick", function(self)
			if checkboxData.callback then
				checkboxData.callback(self:GetChecked())
			end
		end)
		BindBuildScript(leftCheck, "OnEnter", function(self)
			if checkboxData.tooltipTitle then
				BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
				BFL_Tooltip:SetText(checkboxData.tooltipTitle, 1, 1, 1)
				if checkboxData.tooltipDesc then
					BFL_Tooltip:AddLine(checkboxData.tooltipDesc, 0.8, 0.8, 0.8, true)
				end
				BFL_Tooltip:Show()
			end
		end)
		BindBuildScript(leftCheck, "OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	-- Right: Label + Dropdown (optional)
	local rightLabel, dropdown
	if dropdownData then
		rightLabel = BuildRegion("CreateCheckboxDropdown.rightLabel", holder, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
		rightLabel:SetJustifyH("LEFT")
		rightLabel:SetText(dropdownData.label)

		dropdown = Components:CreateModernDropdown(holder, FIXED_CONTROL_WIDTH)
		if not dropdown then
			dropdown = CreateClassicDropdown(
				holder,
				dropdownData.entries,
				dropdownData.isSelectedCallback,
				dropdownData.onSelectionCallback
			)
		else
			if dropdownData.entries and dropdownData.entries.labels and dropdownData.entries.values then
				local entryLabels = dropdownData.entries.labels
				local entryValues = dropdownData.entries.values
				local entryFontPaths = dropdownData.entries.fontPaths
				local useCheckboxes = dropdownData.entries.useCheckboxes
				local dropdownText = dropdown.Text
				local defaultFontObject = GetDefaultDropdownFontObject(2)

				local function ApplySelectionFont(selectionValue)
					if not dropdownText or not entryFontPaths then
						return
					end
					for i = 1, #entryValues do
						if entryValues[i] == selectionValue then
							local fontPath = entryFontPaths[i]
							local fontObject = fontPath and GetDropdownFontObject(fontPath, 2) or defaultFontObject
							if fontObject then
								dropdownText:SetFontObject(fontObject)
							end
							break
						end
					end
				end

				AttachDarkDropdownData(
					dropdown,
					dropdownData.entries,
					dropdownData.isSelectedCallback,
					dropdownData.onSelectionCallback,
					ApplySelectionFont
				)

				local function GetCurrentDropdownText()
					for i = 1, #entryValues do
						if dropdownData.isSelectedCallback(entryValues[i]) then
							return entryLabels[i]
						end
					end
					return entryLabels[1] or ""
				end

				local function GetItemFontObject(selectionValue, index)
					local fontPath = entryFontPaths and entryFontPaths[index]
					return fontPath and GetDropdownFontObject(fontPath, 2) or defaultFontObject
				end

				local function GetSelectionText(selectionValue)
					for i = 1, #entryValues do
						if entryValues[i] == selectionValue then
							return entryLabels[i]
						end
					end
					return entryLabels[1]
				end

				local function UpdateDropdownText(selectionValue)
					dropdown:SetText(GetSelectionText(selectionValue))
					ApplySelectionFont(selectionValue)
				end

				if useCheckboxes then
					BFL.InitializeMultiSelectDropdown(dropdown, {
						labels = entryLabels,
						values = entryValues,
						getItemFontObject = GetItemFontObject,
						preserveMenuFonts = entryFontPaths ~= nil,
					}, dropdownData.isSelectedCallback, function(selectionValue)
						dropdownData.onSelectionCallback(selectionValue)
						UpdateDropdownText(selectionValue)
					end, GetCurrentDropdownText, DROPDOWN_MAX_HEIGHT)
				else
					BFL.InitializeDropdown(dropdown, {
						labels = entryLabels,
						values = entryValues,
						getSelectionText = GetSelectionText,
						getItemFontObject = GetItemFontObject,
						preserveMenuFonts = entryFontPaths ~= nil,
					}, dropdownData.isSelectedCallback, function(selectionValue)
						dropdownData.onSelectionCallback(selectionValue)
						UpdateDropdownText(selectionValue)
					end, DROPDOWN_MAX_HEIGHT)
				end

				for i = 1, #entryValues do
					if dropdownData.isSelectedCallback(entryValues[i]) then
						UpdateDropdownText(entryValues[i])
						break
					end
				end
			end
		end

		BindBuildScript(dropdown, "OnEnter", function(self)
			if dropdownData.tooltipTitle then
				BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
				BFL_Tooltip:SetText(dropdownData.tooltipTitle, 1, 1, 1)
				if dropdownData.tooltipDesc then
					BFL_Tooltip:AddLine(dropdownData.tooltipDesc, 0.8, 0.8, 0.8, true)
				end
				BFL_Tooltip:Show()
			end
		end)
		BindBuildScript(dropdown, "OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	-- Dynamic Resizing Handler
	BindBuildScript(holder, "OnSizeChanged", function(self, width, height)
		if leftLabel and leftCheck then
			leftCheck:ClearAllPoints()
			leftCheck:SetPoint("RIGHT", self, "LEFT", (width / 2) + CHECKBOX_X_OFFSET, 0)

			leftLabel:ClearAllPoints()
			leftLabel:SetPoint("LEFT", self, "LEFT", 0, 0)
			leftLabel:SetPoint("RIGHT", leftCheck, "LEFT", -CONTROL_GAP - CHECKBOX_X_OFFSET, 0)
		end

		if rightLabel and dropdown then
			local dropdownWidth = FIXED_CONTROL_WIDTH
			local modernDropdown = Components:IsModernDropdown(dropdown)
			-- Classic UIDropDownMenu adds ~30px internal padding, so use smaller width.
			if not modernDropdown and BFL.IsClassic then
				dropdownWidth = 120
			end

			dropdown:ClearAllPoints()
			if not modernDropdown then
				dropdown:SetPoint("RIGHT", self, "RIGHT", DROPDOWN_X_OFFSET, 0)
				BFL.SetDropdownWidth(dropdown, dropdownWidth)
			else
				dropdown:SetPoint("RIGHT", self, "RIGHT", 0, 0)
				dropdown:SetWidth(dropdownWidth)
			end

			rightLabel:ClearAllPoints()
			rightLabel:SetPoint("LEFT", self, "LEFT", (width / 2) + (CONTROL_GAP * 2), 0)
			rightLabel:SetPoint("RIGHT", dropdown, "LEFT", -CONTROL_GAP, 0)
		end
	end)

	-- Trigger initial layout
	if holder:GetWidth() > 0 then
		holder:GetScript("OnSizeChanged")(holder, holder:GetWidth(), holder:GetHeight())
	end

	-- Expose for skinning
	holder.LeftCheckbox = leftCheck
	holder.RightDropdown = dropdown

	return holder
end
