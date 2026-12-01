-- SettingsComponents.lua
-- Reusable UI components for Settings panel

local ADDON_NAME, BFL = ...
BFL.SettingsComponents = {}

local Components = BFL.SettingsComponents
local L = BFL.L or BFL_L

local function GetAccentColor(fallbackR, fallbackG, fallbackB, fallbackA)
	if BFL.GetThemeAccentColor then
		return BFL:GetThemeAccentColor(fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1)
	end
	return fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1
end

-- ========================================
-- Constants
-- ========================================
local COMPONENT_HEIGHT = 24 -- Taller for better touch targets/readability
local FIELD_WIDTH = 140 -- Default button width
local PADDING_LEFT = 20
local PADDING_RIGHT = 20
local SPACING_SECTION = -15
local SPACING_OPTION = -10

-- Layout Grid Constants (Dynamic)
-- We no longer use percentage based labels to avoid clipping on narrow items
local CONTROL_GAP = 10 -- Gap between Label and Control
local FIXED_CONTROL_WIDTH = 170 -- Standard width for Dropdowns and Sliders to ensure alignment
local DROPDOWN_MAX_HEIGHT = 300 -- Keep long value lists on-screen and scrollable
local CHECKBOX_X_OFFSET = 4 -- Push checkboxes slightly right to align visual box with Dropdown/Slider edges
local SLIDER_HEIGHT = 22
local SLIDER_TRACK_HEIGHT = 18
local SLIDER_TRACK_INSET_Y = -5
local SLIDER_STEPPER_WIDTH = 14
local SLIDER_STEPPER_HEIGHT = 20
local SLIDER_STEPPER_GAP = 4
local SLIDER_VALUE_WIDTH = 42
local SLIDER_VALUE_GAP = 8
local COLOR_SWATCH_BUTTON_SIZE = 24

-- Alignment Tweaks (Visual Correction)
local DROPDOWN_X_OFFSET = -8 -- Shift Classic Dropdowns left to align visually
local DROPDOWN_WIDTH_BONUS = 8 -- Add the shift back as width

local dropdownFontCache = {}
local dropdownFontCounter = 0
local defaultDropdownFontCache = {}

local function LayoutStepperSlider(slider)
	if not slider then
		return
	end

	slider:SetHeight(SLIDER_HEIGHT)

	local innerSlider = slider.Slider
	if innerSlider then
		innerSlider.BFL_DarkSliderTrackInsets = {
			left = 0,
			right = 0,
			top = SLIDER_TRACK_INSET_Y,
			bottom = SLIDER_TRACK_INSET_Y,
		}
		innerSlider:ClearAllPoints()
		innerSlider:SetPoint("LEFT", slider, "LEFT", SLIDER_STEPPER_WIDTH + SLIDER_STEPPER_GAP, 0)
		innerSlider:SetPoint("RIGHT", slider, "RIGHT", -(SLIDER_STEPPER_WIDTH + SLIDER_STEPPER_GAP), 0)
		innerSlider:SetHeight(SLIDER_TRACK_HEIGHT)
	end

	if slider.Back and innerSlider then
		slider.Back.BFL_DarkSliderStepper = true
		slider.Back:ClearAllPoints()
		slider.Back:SetSize(SLIDER_STEPPER_WIDTH, SLIDER_STEPPER_HEIGHT)
		slider.Back:SetPoint("RIGHT", innerSlider, "LEFT", -SLIDER_STEPPER_GAP, 0)
	end

	if slider.Forward and innerSlider then
		slider.Forward.BFL_DarkSliderStepper = true
		slider.Forward:ClearAllPoints()
		slider.Forward:SetSize(SLIDER_STEPPER_WIDTH, SLIDER_STEPPER_HEIGHT)
		slider.Forward:SetPoint("LEFT", innerSlider, "RIGHT", SLIDER_STEPPER_GAP, 0)
	end
end

local function GetResolvedFontFlags(flags)
	if BFL.FontManager and BFL.FontManager.GetDefaultUIFontFlags then
		return BFL.FontManager:GetDefaultUIFontFlags(flags)
	end
	if BFL.FontManager and BFL.FontManager.GetFontFlags then
		return BFL.FontManager:GetFontFlags(flags)
	end
	return flags
end

local function SafeSetFont(fontObject, fontPath, fontSize, flags)
	if BFL.FontManager and BFL.FontManager.SafeSetFont then
		return BFL.FontManager:SafeSetFont(fontObject, fontPath, fontSize, flags)
	end
	if not fontObject or not fontObject.SetFont or not fontPath or not fontSize then
		return false
	end
	local ok, result = pcall(fontObject.SetFont, fontObject, fontPath, fontSize, flags)
	return ok and result ~= false
end

local function GetFontCacheVariant()
	if BFL.FontManager and BFL.FontManager.IsSlugRenderingAvailable and BFL.FontManager:IsSlugRenderingAvailable() then
		return "SLUG_SUPPORTED"
	end
	return "BASE"
end

local function GetDropdownFontObject(fontPath, sizeOffset)
	if not fontPath then
		return nil
	end
	sizeOffset = sizeOffset or 2
	local cacheKey = fontPath .. "|+" .. tostring(sizeOffset) .. "|" .. GetFontCacheVariant()
	local fontObject = dropdownFontCache[cacheKey]
	if not fontObject then
		local baseFont = _G.BetterFriendlistFontNormalSmall or _G.GameFontNormalSmall
		local _, baseSize, baseFlags = baseFont:GetFont()
		local previewSize = (baseSize or 12) + sizeOffset
		dropdownFontCounter = dropdownFontCounter + 1
		fontObject = CreateFont("BFLDropdownFont" .. tostring(dropdownFontCounter))
		SafeSetFont(fontObject, fontPath, previewSize, GetResolvedFontFlags(baseFlags))
		dropdownFontCache[cacheKey] = fontObject
	end
	return fontObject
end

local function GetDefaultDropdownFontObject(sizeOffset)
	sizeOffset = sizeOffset or 2
	local cacheKey = tostring(sizeOffset) .. "|" .. GetFontCacheVariant()
	local fontObject = defaultDropdownFontCache[cacheKey]
	if not fontObject then
		local baseFont = _G.BetterFriendlistFontNormalSmall or _G.GameFontNormalSmall
		local _, baseSize, baseFlags = baseFont:GetFont()
		local previewSize = (baseSize or 12) + sizeOffset
		dropdownFontCounter = dropdownFontCounter + 1
		fontObject = CreateFont("BFLDropdownDefaultFont" .. tostring(dropdownFontCounter))
		SafeSetFont(fontObject, select(1, baseFont:GetFont()), previewSize, GetResolvedFontFlags(baseFlags))
		defaultDropdownFontCache[cacheKey] = fontObject
	end
	return fontObject
end

-- ========================================
-- HEADERS
-- ========================================
function Components:CreateHeader(parent, text, sectionKey)
	local holder = CreateFrame("Frame", nil, parent)
	holder.BFL_SettingsSectionHeader = true
	holder.BFL_LegacySectionKey = sectionKey
	holder:SetPoint("LEFT", 5, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)
	holder.text = holder:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormalLarge")
	holder.text:SetText(text)
	holder.text:SetPoint("LEFT", 0, 0)
	holder.text:SetPoint("RIGHT", 0, 0)
	holder.text:SetJustifyH("LEFT")
	holder:SetHeight(COMPONENT_HEIGHT + 5) -- More breathing room
	return holder
end

-- ========================================
-- CHECKBOX (Label Left, Checkbox Right - Aligned Right)
-- ========================================
function Components:CreateCheckbox(parent, labelText, initialValue, callback)
	-- Allow table-based signature for convenience: {label, initialValue, callback, tooltipTitle, tooltipDesc, disabled}
	local opts
	if type(labelText) == "table" then
		opts = labelText
		labelText = opts.label
		initialValue = opts.initialValue
		callback = opts.callback
	end

	if labelText == nil then
		labelText = ""
	end

	if callback == nil then
		callback = function() end
	end
	local holder = CreateFrame("Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder:SetHeight(COMPONENT_HEIGHT)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Choose template based on game version
	local template = "SettingsCheckboxTemplate"
	if BFL.IsClassic then
		template = "InterfaceOptionsCheckButtonTemplate"
	end

	-- Checkbox dynamic positioning (RIGHT ALIGNED)
	local checkBox = CreateFrame("CheckButton", nil, holder, template)
	checkBox.BFL_SettingsCheckboxBorderInset = CHECKBOX_X_OFFSET
	-- Default size for these templates is usually 26x26 or 30x29
	-- We anchor it to the RIGHT to ensure alignment across all indented items
	checkBox:SetPoint("RIGHT", holder, "RIGHT", CHECKBOX_X_OFFSET, 0)

	-- Label: Fills remaining space
	local label = holder:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
	label:SetPoint("LEFT", 0, 0)
	label:SetPoint("RIGHT", checkBox, "LEFT", -CONTROL_GAP - CHECKBOX_X_OFFSET, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false) -- Prevent vertical clipping in fixed height row
	label:SetText(labelText)

	-- Clean text
	if checkBox.Text then
		checkBox.Text:SetText("")
	else
		local regions = { checkBox:GetRegions() }
		for _, region in ipairs(regions) do
			if region:GetObjectType() == "FontString" then
				region:SetText("")
			end
		end
	end
	if checkBox.SetText then
		checkBox:SetText("")
	end

	checkBox:SetChecked(initialValue)
	checkBox:SetScript("OnClick", function(self)
		callback(self:GetChecked())
	end)

	-- Clean tooltip handling
	checkBox:SetScript("OnEnter", function() end)
	checkBox:SetScript("OnLeave", function() end)

	holder.SetTooltip = function(_, title, desc)
		holder.BFL_SettingDescriptions = { desc or title }
		checkBox:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(title, 1, 1, 1)
			if desc then
				BFL_Tooltip:AddLine(desc, 0.8, 0.8, 0.8, true)
			end
			BFL_Tooltip:Show()
		end)
		checkBox:SetScript("OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	-- Apply tooltip immediately if provided via table signature
	if opts and opts.tooltipTitle then
		holder:SetTooltip(opts.tooltipTitle, opts.tooltipDesc)
	end

	-- Respect disabled flag from table signature
	if opts and opts.disabled then
		checkBox:Disable()
	end

	function holder:SetValue(value)
		checkBox:SetChecked(value)
	end

	function holder:GetValue()
		return checkBox:GetChecked()
	end

	holder.Label = label -- Expose label
	holder.checkBox = checkBox
	return holder
end

-- ========================================
-- SLIDER (Label Left, Slider Right - Grid Aligned)
-- ========================================
function Components:CreateSlider(parent, labelText, min, max, initialValue, formatter, callback, controlWidth)
	formatter = formatter or tostring

	local holder = CreateFrame("Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder.ControlWidth = controlWidth
	holder.BFL_ComparisonRange = { min, max, formatter }
	holder:SetHeight(COMPONENT_HEIGHT)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Label
	holder.Label = holder:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
	holder.Label:SetJustifyH("LEFT")
	holder.Label:SetText(labelText)

	-- Slider: Dynamic positioning
	holder.Slider = CreateFrame("Slider", nil, holder, "MinimalSliderWithSteppersTemplate")
	holder.Slider:SetHeight(SLIDER_HEIGHT)
	holder.Slider:SetWidth((holder.ControlWidth or FIXED_CONTROL_WIDTH) - SLIDER_VALUE_WIDTH - SLIDER_VALUE_GAP)
	LayoutStepperSlider(holder.Slider)

	holder.ValueLabel = holder:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
	holder.ValueLabel:SetJustifyH("RIGHT")
	holder.ValueLabel:SetWidth(SLIDER_VALUE_WIDTH)
	holder.ValueLabel:SetText(formatter(initialValue))

	-- Dynamic Resizing Handler
	holder:SetScript("OnSizeChanged", function(self, width, height)
		local controlWidth = holder.ControlWidth or FIXED_CONTROL_WIDTH

		holder.ValueLabel:ClearAllPoints()
		holder.ValueLabel:SetPoint("RIGHT", self, "RIGHT", 0, 0)

		holder.Slider:ClearAllPoints()
		holder.Slider:SetPoint("RIGHT", holder.ValueLabel, "LEFT", -SLIDER_VALUE_GAP, 0)
		holder.Slider:SetWidth(controlWidth - SLIDER_VALUE_WIDTH - SLIDER_VALUE_GAP)
		LayoutStepperSlider(holder.Slider)

		-- Label takes remaining space
		holder.Label:ClearAllPoints()
		holder.Label:SetPoint("LEFT", self, "LEFT", 0, 0)
		holder.Label:SetPoint("RIGHT", holder.Slider, "LEFT", -CONTROL_GAP, 0)
	end)

	-- Trigger initial layout
	if holder:GetWidth() > 0 then
		holder:GetScript("OnSizeChanged")(holder, holder:GetWidth(), holder:GetHeight())
	end

	holder.Slider:Init(initialValue, min, max, max - min, {})

	holder.Slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
		if not holder.isUpdatingStep then
			callback(value)
			holder.ValueLabel:SetText(formatter(value))
		end
	end)

	function holder:SetValue(value)
		holder.Slider:SetValue(value)
		holder.ValueLabel:SetText(formatter(value))
	end

	function holder:GetValue()
		return holder.Slider:GetValue()
	end

	function holder:SetControlWidth(width)
		holder.ControlWidth = width
		local layout = holder:GetScript("OnSizeChanged")
		if layout then
			layout(holder, holder:GetWidth(), holder:GetHeight())
		end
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
		holder.ValueLabel:SetText(formatter(currentVal))

		if holder.Slider.SetValueStep then
			holder.Slider:SetValueStep(step)
		end
		if holder.Slider.SetObeyStepOnDrag then
			holder.Slider:SetObeyStepOnDrag(true)
		end
		holder.Slider.stepSize = step

		-- Restore callback processing
		holder.isUpdatingStep = false
	end

	return holder
end

-- ========================================
-- DROPDOWN (Label Left, Dropdown Right - Grid Aligned)
-- ========================================
-- Classic dropdown counter
local classicDropdownCounter = 0

local function AttachDarkDropdownData(dropdown, entries, isSelectedCallback, onSelectionCallback, applySelectionFont)
	if not dropdown or not entries or not entries.labels or not entries.values then
		return
	end

	local entryLabels = entries.labels
	local entryValues = entries.values
	local entryFontPaths = entries.fontPaths
	local defaultFontObject = GetDefaultDropdownFontObject(2)

	dropdown.BFL_DarkDropdownData = {
		labels = entryLabels,
		values = entryValues,
		useCheckboxes = entries.useCheckboxes,
		isSelected = isSelectedCallback,
		onSelect = onSelectionCallback,
		isOptionEnabled = entries.isOptionEnabled,
		getOptionTooltip = entries.getOptionTooltip,
		applyFont = applySelectionFont,
		getFontObject = function(index)
			local fontPath = entryFontPaths and entryFontPaths[index]
			return fontPath and GetDropdownFontObject(fontPath, 2) or defaultFontObject
		end,
		setText = function(value)
			if entries.getSelectionText then
				local label = entries.getSelectionText()
				BFL.SetDropdownText(dropdown, label)
				return
			end
			for i = 1, #entryValues do
				if entryValues[i] == value then
					local label = entryLabels[i]
					BFL.SetDropdownText(dropdown, label)
					return
				end
			end
		end,
	}
end

function Components:IsModernDropdown(dropdown)
	return BFL.IsModernDropdown(dropdown)
end

local function CanUseModernSettingsDropdown()
	return BFL.CanCreateModernDropdown and BFL.CanCreateModernDropdown()
end

function Components:CreateModernDropdown(parent, width, textFontObject)
	if not CanUseModernSettingsDropdown() then
		return nil
	end

	local dropdown
	if BFL.CreateDropdown then
		dropdown = BFL.CreateDropdown(parent, nil, width, true)
	else
		dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
		dropdown:SetWidth(width)
	end
	if not self:IsModernDropdown(dropdown) then
		return nil
	end

	if dropdown.SetWidth then
		dropdown:SetWidth(width)
	end
	if dropdown.SetNormalFontObject then
		dropdown:SetNormalFontObject("BetterFriendlistFontHighlightSmall")
		dropdown:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
		dropdown:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
	end
	if dropdown.Text then
		dropdown.Text:SetFontObject(textFontObject or GetDefaultDropdownFontObject(2))
		dropdown.Text:SetJustifyH("LEFT")
	end
	return dropdown
end

local function CreateClassicDropdown(parent, entries, isSelectedCallback, onSelectionCallback)
	classicDropdownCounter = classicDropdownCounter + 1
	local dropdownName = "BFLSettingsDropdown" .. classicDropdownCounter

	local dropdown
	if BFL.CreateDropdown then
		dropdown = BFL.CreateDropdown(parent, dropdownName, 150, { forceLegacy = true })
	else
		dropdown = CreateFrame("Frame", dropdownName, parent, "UIDropDownMenuTemplate")
	end
	-- Note: UIDropDownMenu widths are quirky. 150 width + padding buttons ~ 180 total

	local entryLabels = entries.labels
	local entryValues = entries.values
	local entryFontPaths = entries.fontPaths
	local useCheckboxes = entries.useCheckboxes
	local dropdownText = _G[dropdownName .. "Text"]
	local defaultFontObject = GetDefaultDropdownFontObject(2)
	local getSelectionText = entries.getSelectionText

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

	dropdown.isSelectedCallback = isSelectedCallback
	dropdown.onSelectionCallback = onSelectionCallback
	AttachDarkDropdownData(dropdown, entries, isSelectedCallback, onSelectionCallback, ApplySelectionFont)

	local function UpdateDropdownText(selectionValue)
		if getSelectionText then
			BFL.SetDropdownText(dropdown, getSelectionText())
			return
		end
		for i = 1, #entryValues do
			if entryValues[i] == selectionValue then
				BFL.SetDropdownText(dropdown, entryLabels[i])
				ApplySelectionFont(selectionValue)
				return
			end
		end
	end

	local function GetCurrentDropdownText()
		if getSelectionText then
			return getSelectionText()
		end
		for i = 1, #entryValues do
			if isSelectedCallback(entryValues[i]) then
				return entryLabels[i]
			end
		end
		return entryLabels[1] or ""
	end

	local function GetItemFontObject(selectionValue, index)
		local fontPath = entryFontPaths and entryFontPaths[index]
		return fontPath and GetDropdownFontObject(fontPath, 2) or defaultFontObject
	end

	local function RefreshCheckboxDropdown()
		BFL.RefreshDropdown(dropdown)
	end

	if useCheckboxes then
		BFL.InitializeMultiSelectDropdown(dropdown, {
			labels = entryLabels,
			values = entryValues,
			getItemFontObject = GetItemFontObject,
			preserveMenuFonts = entryFontPaths ~= nil,
		}, isSelectedCallback, function(selectionValue)
			onSelectionCallback(selectionValue)
			UpdateDropdownText(selectionValue)
			RefreshCheckboxDropdown()
		end, GetCurrentDropdownText, DROPDOWN_MAX_HEIGHT)
	else
		BFL.InitializeDropdown(dropdown, {
			labels = entryLabels,
			values = entryValues,
			isOptionEnabled = entries.isOptionEnabled,
			getOptionTooltip = entries.getOptionTooltip,
			getSelectionText = function(selectionValue)
				if getSelectionText then
					return getSelectionText()
				end
				for i = 1, #entryValues do
					if entryValues[i] == selectionValue then
						ApplySelectionFont(selectionValue)
						return entryLabels[i]
					end
				end
				return entryLabels[1] or ""
			end,
			getItemFontObject = GetItemFontObject,
			preserveMenuFonts = entryFontPaths ~= nil,
		}, isSelectedCallback, function(selectionValue)
			onSelectionCallback(selectionValue)
			UpdateDropdownText(selectionValue)
		end, DROPDOWN_MAX_HEIGHT)
	end

	if getSelectionText then
		BFL.SetDropdownText(dropdown, getSelectionText())
	else
		for i = 1, #entryValues do
			if isSelectedCallback(entryValues[i]) then
				UpdateDropdownText(entryValues[i])
				break
			end
		end
	end

	BFL.SetDropdownWidth(dropdown, 150)
	BFL.JustifyDropdownText(dropdown, "LEFT")

	-- Classic + ElvUI: Expand clickable button area
	if BFL.IsClassic then
		local isElvUIActive = BFL.IsElvUISkinActive and BFL:IsElvUISkinActive()
		if isElvUIActive then
			local button = _G[dropdownName .. "Button"]
			if button then
				-- Make button fill the entire dropdown width (150px base + padding)
				button:SetSize(150, 24)
				button:ClearAllPoints()
				button:SetPoint("CENTER", dropdown, "CENTER", 0, 0)
			end
		end
	end

	return dropdown
end

function Components:CreateDropdown(parent, labelText, entries, isSelectedCallback, onSelectionCallback, controlWidth)
	local holder = CreateFrame("Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder.BFL_SettingChoices = entries and entries.labels
	holder.BFL_ComparisonChoices = entries
	holder.BFL_ComparisonIsSelected = isSelectedCallback
	holder.ControlWidth = controlWidth
	holder:SetHeight(COMPONENT_HEIGHT + 8) -- Dropdowns are taller
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Label
	local label = holder:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlight")
	label:SetJustifyH("LEFT")
	label:SetText(labelText)

	local dropdown = Components:CreateModernDropdown(holder, controlWidth or FIXED_CONTROL_WIDTH)

	if not dropdown then
		dropdown = CreateClassicDropdown(holder, entries, isSelectedCallback, onSelectionCallback)
	else
		if entries and entries.labels and entries.values then
			local entryLabels = entries.labels
			local entryValues = entries.values
			local entryFontPaths = entries.fontPaths
			local useCheckboxes = entries.useCheckboxes
			local dropdownText = dropdown.Text
			local defaultFontObject = GetDefaultDropdownFontObject(2)
			local getSelectionText = entries.getSelectionText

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

			local function GetCurrentDropdownText()
				if getSelectionText then
					return getSelectionText()
				end
				for i = 1, #entryValues do
					if isSelectedCallback(entryValues[i]) then
						return entryLabels[i]
					end
				end
				return entryLabels[1] or ""
			end

			local function GetItemFontObject(selectionValue, index)
				local fontPath = entryFontPaths and entryFontPaths[index]
				return fontPath and GetDropdownFontObject(fontPath, 2) or defaultFontObject
			end

			local function UpdateDropdownText(selectionValue)
				if getSelectionText then
					dropdown:SetText(getSelectionText())
					return
				end
				for i = 1, #entryValues do
					if entryValues[i] == selectionValue then
						dropdown:SetText(entryLabels[i])
						ApplySelectionFont(selectionValue)
						return
					end
				end
			end

			AttachDarkDropdownData(dropdown, entries, isSelectedCallback, onSelectionCallback, ApplySelectionFont)

			if useCheckboxes then
				BFL.InitializeMultiSelectDropdown(dropdown, {
					labels = entryLabels,
					values = entryValues,
					getItemFontObject = GetItemFontObject,
					preserveMenuFonts = entryFontPaths ~= nil,
				}, isSelectedCallback, function(selectionValue)
					onSelectionCallback(selectionValue)
					UpdateDropdownText(selectionValue)
				end, GetCurrentDropdownText, DROPDOWN_MAX_HEIGHT)
			else
				BFL.InitializeDropdown(dropdown, {
					labels = entryLabels,
					values = entryValues,
					isOptionEnabled = entries.isOptionEnabled,
					getOptionTooltip = entries.getOptionTooltip,
					getSelectionText = function(selectionValue)
						if getSelectionText then
							return getSelectionText()
						end
						for i = 1, #entryValues do
							if entryValues[i] == selectionValue then
								ApplySelectionFont(selectionValue)
								return entryLabels[i]
							end
						end
						return entryLabels[1] or ""
					end,
					getItemFontObject = GetItemFontObject,
					preserveMenuFonts = entryFontPaths ~= nil,
				}, isSelectedCallback, function(selectionValue)
					onSelectionCallback(selectionValue)
					UpdateDropdownText(selectionValue)
				end, DROPDOWN_MAX_HEIGHT)
			end

			if getSelectionText then
				dropdown:SetText(getSelectionText())
			else
				for i = 1, #entryValues do
					if isSelectedCallback(entryValues[i]) then
						UpdateDropdownText(entryValues[i])
						break
					end
				end
			end
		end
	end

	-- Dynamic Resizing Handler
	holder:SetScript("OnSizeChanged", function(self, width, height)
		-- Valid dropdown width
		local dropdownWidth = holder.ControlWidth or FIXED_CONTROL_WIDTH

		-- Dropdown positioning (Right Aligned)
		if not Components:IsModernDropdown(dropdown) then
			dropdown:ClearAllPoints()
			dropdown:SetPoint("RIGHT", self, "RIGHT", DROPDOWN_X_OFFSET, 0)
			BFL.SetDropdownWidth(dropdown, dropdownWidth)
		else
			dropdown:ClearAllPoints()
			dropdown:SetPoint("RIGHT", self, "RIGHT", 0, 0)
			dropdown:SetWidth(dropdownWidth)
		end

		-- Label (Left Aligned, Fills remaining)
		label:ClearAllPoints()
		label:SetPoint("LEFT", 0, 0)
		label:SetPoint("RIGHT", self, "RIGHT", -dropdownWidth - CONTROL_GAP - 5, 0) -- Adjusted padding
	end)

	-- Trigger initial layout
	if holder:GetWidth() > 0 then
		holder:GetScript("OnSizeChanged")(holder, holder:GetWidth(), holder:GetHeight())
	end

	holder.Label = label
	holder.DropDown = dropdown

	function holder:SetControlWidth(width)
		holder.ControlWidth = width
		local layout = holder:GetScript("OnSizeChanged")
		if layout then
			layout(holder, holder:GetWidth(), holder:GetHeight())
		end
	end

	holder.SetTooltip = function(_, title, desc)
		holder.BFL_SettingDescriptions = { desc or title }
		dropdown:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(title, 1, 1, 1)
			if desc then
				BFL_Tooltip:AddLine(desc, 0.8, 0.8, 0.8, true)
			end
			BFL_Tooltip:Show()
		end)
		dropdown:SetScript("OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	return holder
end

-- ========================================
-- COLOR PICKER (Label Left, Button Right - Grid Aligned)
-- ========================================
function Components:CreateColorPicker(parent, labelText, initialColor, callback, opts)
	opts = opts or {}
	local holder = CreateFrame("Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder.BFL_SettingDescriptions = opts.tooltipDesc and { opts.tooltipDesc }

	holder:SetHeight(COMPONENT_HEIGHT)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Label
	local label = holder:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlight")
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
		colorButton = CreateFrame("Button", nil, holder)
		colorButton:SetSize(COLOR_SWATCH_BUTTON_SIZE, COLOR_SWATCH_BUTTON_SIZE)
	end
	colorButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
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

	holder:SetScript("OnSizeChanged", function(self)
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

	local colorBorder = colorButton:CreateTexture(nil, "BACKGROUND")
	colorBorder:SetAllPoints(colorButton)
	colorBorder:SetColorTexture(0, 0, 0, 0)

	local colorSwatch = colorButton:CreateTexture(nil, "ARTWORK")
	if opts.actionText then
		colorSwatch:SetSize(14, 14)
		colorSwatch:SetPoint("RIGHT", colorButton, "RIGHT", -8, 0)
	else
		colorSwatch:SetPoint("TOPLEFT", colorButton, "TOPLEFT", 3, -3)
		colorSwatch:SetPoint("BOTTOMRIGHT", colorButton, "BOTTOMRIGHT", -3, 3)
	end

	local automaticMark
	if resetButton then
		automaticMark = colorButton:CreateTexture(nil, "OVERLAY")
		automaticMark:SetSize(10, 2)
		automaticMark:SetPoint("CENTER", colorSwatch, "CENTER")
		automaticMark:SetColorTexture(0.65, 0.65, 0.65, 1)
	end

	-- Highlight
	-- Removed by user request to prevent color distortion
	-- colorButton:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")

	-- Tooltip
	colorButton:SetScript("OnEnter", function(self)
		BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
		BFL_Tooltip:SetText(opts.tooltipTitle or L.SETTINGS_FONT_COLOR or "Font Color", GetAccentColor(1, 0.82, 0, 1))
		BFL_Tooltip:AddLine(opts.tooltipDesc or L.TOOLTIP_GROUP_COLOR_DESC or "Click to change color", 1, 1, 1, true)
		if holder.currentColor == nil and opts.automaticText then
			BFL_Tooltip:AddLine(opts.automaticText)
		elseif opts.resetCallback then
			BFL_Tooltip:AddLine(opts.resetTooltip or "Right-click to reset", 0.75, 0.75, 0.75, true)
		end
		BFL_Tooltip:Show()
	end)
	colorButton:SetScript("OnLeave", function()
		BFL_Tooltip:Hide()
	end)

	function holder:SetColor(r, g, b, a)
		if r == nil and resetButton then
			holder.currentColor = nil
			colorSwatch:SetColorTexture(0.12, 0.12, 0.12, 1)
			automaticMark:Show()
			resetButton:Disable()
			if opts.actionText then resetButton:Hide() end
		else
			holder.currentColor = { r = r, g = g, b = b, a = a or 1 }
			colorSwatch:SetColorTexture(r, g, b, a or 1)
			if resetButton then
				automaticMark:Hide()
				resetButton:Enable()
				resetButton:Show()
			end
		end
		AnchorLabel()
	end

	if not initialColor and resetButton then
		holder:SetColor()
	else
		holder:SetColor(
			initialColor and initialColor.r or 1,
			initialColor and initialColor.g or 1,
			initialColor and initialColor.b or 1,
			initialColor and initialColor.a or 1
		)
	end

	colorButton:SetScript("OnClick", function(_, buttonName)
		if buttonName == "RightButton" and opts.resetCallback then
			opts.resetCallback(holder)
			return
		end

		local color = holder.currentColor
		local r, g, b, a = 1, 1, 1, 1
		if color then r, g, b, a = color.r, color.g, color.b, color.a end

		if BFL.ShowColorPicker then
			local pickerAlpha = a
			if opts.opaque then pickerAlpha = nil end
			if opts.captureCallbacks then
				local changed, restore = opts.captureCallbacks(r, g, b)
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

	holder.colorButton = colorButton

	return holder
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
	local holder = CreateFrame("Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder:SetHeight(COMPONENT_HEIGHT)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Label
	holder.Label = holder:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
	holder.Label:SetJustifyH("LEFT")
	holder.Label:SetText(labelText)

	-- Color Button (Right aligned)
	local colorButton = CreateFrame("Button", nil, holder)
	colorButton:SetSize(COLOR_SWATCH_BUTTON_SIZE, COLOR_SWATCH_BUTTON_SIZE)

	local colorBorder = colorButton:CreateTexture(nil, "BACKGROUND")
	colorBorder:SetAllPoints(colorButton)
	colorBorder:SetColorTexture(0, 0, 0, 0)

	local colorSwatch = colorButton:CreateTexture(nil, "ARTWORK")
	colorSwatch:SetPoint("TOPLEFT", colorButton, "TOPLEFT", 3, -3)
	colorSwatch:SetPoint("BOTTOMRIGHT", colorButton, "BOTTOMRIGHT", -3, 3)

	-- Highlight
	-- Removed by user request to prevent color distortion
	-- colorButton:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")

	-- Tooltip
	colorButton:SetScript("OnEnter", function(self)
		BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
		BFL_Tooltip:SetText(L.SETTINGS_FONT_COLOR or "Font Color", GetAccentColor(1, 0.82, 0, 1))
		BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC or "Click to change color", 1, 1, 1, true)
		BFL_Tooltip:Show()
	end)
	colorButton:SetScript("OnLeave", function()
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

	colorButton:SetScript("OnClick", function()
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
	holder.Slider = CreateFrame("Slider", nil, holder, "MinimalSliderWithSteppersTemplate")
	holder.Slider:SetHeight(SLIDER_HEIGHT)
	LayoutStepperSlider(holder.Slider)

	-- Value Label (Centered in gap)
	holder.ValueLabel = holder:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
	holder.ValueLabel:SetJustifyH("CENTER")

	-- Layout Handler
	holder:SetScript("OnSizeChanged", function(self, width, height)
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

	-- Init slider without built-in label (we use our own)
	holder.Slider:Init(initialValue, min, max, max - min, {})

	-- Set initial text
	holder.ValueLabel:SetText(formatter(initialValue))

	holder.Slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
		if not holder.isUpdatingStep then
			sliderCallback(value)
			holder.ValueLabel:SetText(formatter(value))
		end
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
-- INSET SECTION (Visual grouping)
-- InsetFrameTemplate may not exist in Classic - create manual fallback
-- ========================================
function Components:CreateInsetSection(parent, height)
	local inset

	-- Check if InsetFrameTemplate exists (may not be in all Classic versions)
	if BFL.IsClassic then
		-- Classic: Create simple bordered frame manually
		inset = CreateFrame("Frame", nil, parent, "BackdropTemplate")
		inset:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 16,
			edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
		inset:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
	else
		-- Retail: Use standard InsetFrameTemplate
		inset = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
	end

	inset:SetPoint("LEFT", 20, 0)
	inset:SetPoint("RIGHT", -20, 0)
	inset:SetHeight(height or 100)
	return inset
end

-- ========================================
-- SPACER (Empty frame for spacing)
-- ========================================
function Components:CreateSpacer(parent, height)
	local spacer = CreateFrame("Frame", nil, parent)
	spacer:SetHeight(height or math.abs(SPACING_SECTION))
	spacer:SetPoint("LEFT")
	spacer:SetPoint("RIGHT")
	return spacer
end

-- ========================================
-- ROW WITH TWO BUTTONS (For Arrow Up/Down controls)
-- ========================================
function Components:GetActionButtonTemplate(legacyTemplate)
	local friendsUI = BFL.IsMainline and BFL:GetModule("FriendsUI")
	if friendsUI and friendsUI:IsModernActive() then
		return "SharedButtonTemplate"
	end
	return legacyTemplate or "UIPanelButtonTemplate"
end

local function ResizeActionButton(button, template)
	if template == "UIPanelDynamicResizeButtonTemplate" then
		DynamicResizeButton_Resize(button)
	else
		button:SetSize(math.max(72, button:GetFontString():GetStringWidth() + 26), 24)
	end
end

function Components:CreateButtonRow(parent, leftText, rightText, leftCallback, rightCallback)
	local holder = CreateFrame("Frame", nil, parent)
	holder.BFL_SearchLabels = { leftText, rightText }
	holder:SetHeight(COMPONENT_HEIGHT)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	local template = self:GetActionButtonTemplate("UIPanelDynamicResizeButtonTemplate")
	local leftButton = CreateFrame("Button", nil, holder, template)
	leftButton.BFL_SettingsActionButton = true
	leftButton:SetText(leftText)
	leftButton:SetNormalFontObject("BetterFriendlistFontNormalSmall")
	leftButton:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
	leftButton:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
	ResizeActionButton(leftButton, template)
	leftButton:SetPoint("LEFT", 20, 0)
	leftButton:SetScript("OnClick", leftCallback)
	holder.LeftButton = leftButton

	-- Right Button (if provided)
	if rightText and rightCallback then
		local rightButton = CreateFrame("Button", nil, holder, template)
		rightButton.BFL_SettingsActionButton = true
		rightButton:SetText(rightText)
		rightButton:SetNormalFontObject("BetterFriendlistFontNormalSmall")
		rightButton:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
		rightButton:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
		ResizeActionButton(rightButton, template)
		rightButton:SetPoint("LEFT", leftButton, "RIGHT", 10, 0)
		rightButton:SetScript("OnClick", rightCallback)
		holder.RightButton = rightButton
	end

	return holder
end

-- ========================================
-- Helper: Anchor chain for vertical stacking
-- ========================================
function Components:AnchorChain(frames, startY)
	startY = startY or 0
	for i, frame in ipairs(frames) do
		if i == 1 then
			frame:SetPoint("TOP", 0, startY)
		else
			-- Check if previous frame is a header or spacer for different spacing
			local prevFrame = frames[i - 1]
			local spacing = SPACING_OPTION

			-- Headers get more spacing before them
			if frame.text and frame:GetHeight() == COMPONENT_HEIGHT then
				-- This is likely a header
				spacing = SPACING_SECTION
			end

			frame:SetPoint("TOP", prevFrame, "BOTTOM", 0, spacing)
		end
	end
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
	local holder = CreateFrame("Button", nil, parent)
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
		dragControl = CreateFrame("Button", nil, holder)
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
		dragControl:SetScript("OnDragStart", function()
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
		dragControl:SetScript("OnDragStop", function()
			if not holder.BFL_Dragging then return end
			StopDrag()
			onDragStop(holder)
		end)
		if orderOptions then
			holder:HookScript("OnHide", function()
				if not holder.BFL_Dragging then return end
				StopDrag()
				orderOptions.cancel(holder)
			end)
		end
	end

	-- Background
	holder.bg = holder:CreateTexture(nil, "BACKGROUND")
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
	holder.dragHandle = holder:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
	holder.dragHandle:SetPoint("LEFT", 5, 0)
	holder.dragHandle:SetText(":::")
	holder.dragHandle:SetTextColor(0.5, 0.5, 0.5)
	if orderOptions then holder.dragHandle:Hide() end

	-- Order number
	holder.orderText = holder:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
	holder.orderText:SetPoint("LEFT", holder.dragHandle, "RIGHT", 5, 0)
	holder.orderText:SetWidth(26) -- Reserve space for up to 3 digits
	holder.orderText:SetJustifyH("RIGHT")
	holder.orderText:SetText(orderIndex)
	holder.orderText:SetTextColor(0.7, 0.7, 0.7)

	-- Item text
	holder.nameText = holder:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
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
		holder.deleteButton = CreateFrame("Button", nil, holder, self:GetActionButtonTemplate())
		holder.deleteButton.BFL_GroupOrderAction = true
		holder.deleteButton:SetSize(28, 28)
		holder.deleteButton:SetPoint("RIGHT", rightOffset, 0)

		local texturePath = "Interface\\AddOns\\BetterFriendlist\\Icons\\trash-2"

		-- Create 8 shadows for outline effect to match Group Arrow style
		for x = -1, 1 do
			for y = -1, 1 do
				if not (x == 0 and y == 0) then
					local shadow = holder.deleteButton:CreateTexture(nil, "ARTWORK")
					shadow:SetSize(18, 18)
					shadow:SetPoint("CENTER", x, y)
					shadow:SetTexture(texturePath)
					shadow:SetDesaturated(true)
					shadow:SetVertexColor(0, 0, 0, 1)
				end
			end
		end

		-- Icon texture
		local deleteIcon = holder.deleteButton:CreateTexture(nil, "OVERLAY")
		deleteIcon:SetSize(18, 18)
		deleteIcon:SetPoint("CENTER")
		deleteIcon:SetTexture(texturePath)
		deleteIcon:SetVertexColor(GetAccentColor(1, 0.82, 0, 1))
		holder.deleteButton.icon = deleteIcon

		holder.deleteButton:SetScript("OnClick", function()
			if onDelete then
				onDelete()
			end
		end)
		holder.deleteButton:SetScript("OnEnter", function(self)
			if not orderOptions then self.icon:SetVertexColor(1, 1, 1) end
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.SETTINGS_DELETE_GROUP or "Delete Group", 1, 0.1, 0.1)
			BFL_Tooltip:AddLine(L.SETTINGS_DELETE_GROUP_DESC or "Delete this custom group", 0.8, 0.8, 0.8, true)
			BFL_Tooltip:Show()
		end)
		holder.deleteButton:SetScript("OnLeave", function(self)
			if not orderOptions then self.icon:SetVertexColor(GetAccentColor(1, 0.82, 0, 1)) end
			BFL_Tooltip:Hide()
		end)
	end

	-- Reserve space to keep alignment with rows that have a delete button
	rightOffset = rightOffset - 30

	-- Rename button (optional)
	if onRename then
		holder.renameButton = CreateFrame("Button", nil, holder, self:GetActionButtonTemplate())
		holder.renameButton.BFL_GroupOrderAction = true
		holder.renameButton:SetSize(28, 28)
		holder.renameButton:SetPoint("RIGHT", rightOffset, 0)
		rightOffset = rightOffset - 35 -- Extra gap

		local texturePath = "Interface\\AddOns\\BetterFriendlist\\Icons\\edit"

		-- Create 8 shadows for outline effect to match Group Arrow style
		for x = -1, 1 do
			for y = -1, 1 do
				if not (x == 0 and y == 0) then
					local shadow = holder.renameButton:CreateTexture(nil, "ARTWORK")
					shadow:SetSize(18, 18)
					shadow:SetPoint("CENTER", x, y)
					shadow:SetTexture(texturePath)
					shadow:SetDesaturated(true)
					shadow:SetVertexColor(0, 0, 0, 1)
				end
			end
		end

		-- Icon texture
		local renameIcon = holder.renameButton:CreateTexture(nil, "OVERLAY")
		renameIcon:SetSize(18, 18)
		renameIcon:SetPoint("CENTER")
		renameIcon:SetTexture(texturePath)
		renameIcon:SetVertexColor(GetAccentColor(1, 0.82, 0, 1))
		holder.renameButton.icon = renameIcon

		holder.renameButton:SetScript("OnClick", function()
			if onRename then
				onRename()
			end
		end)
		holder.renameButton:SetScript("OnEnter", function(self)
			if not orderOptions then self.icon:SetVertexColor(1, 1, 1) end
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.SETTINGS_RENAME_GROUP or "Rename", 1, 1, 1)
			BFL_Tooltip:AddLine(L.TOOLTIP_RENAME_DESC or "Rename this group", 0.8, 0.8, 0.8, true)
			BFL_Tooltip:Show()
		end)
		holder.renameButton:SetScript("OnLeave", function(self)
			if not orderOptions then self.icon:SetVertexColor(GetAccentColor(1, 0.82, 0, 1)) end
			BFL_Tooltip:Hide()
		end)
	end

	-- Arrow Color Button (New)
	if onArrowColor then
		holder.arrowColorButton = CreateFrame("Button", nil, holder)
		holder.arrowColorButton.BFL_DarkNoButtonChrome = true
		holder.arrowColorButton:SetSize(28, 28)
		holder.arrowColorButton:SetPoint("RIGHT", rightOffset, 0)
		rightOffset = rightOffset - 35

		holder.arrowColorBorder = holder.arrowColorButton:CreateTexture(nil, "BACKGROUND")
		holder.arrowColorBorder:SetAllPoints(holder.arrowColorButton)
		holder.arrowColorBorder:SetColorTexture(0, 0, 0, 0)

		holder.arrowColorSwatch = holder.arrowColorButton:CreateTexture(nil, "ARTWORK")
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
		holder.arrowColorButton:SetScript("OnClick", function(self, button)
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
		holder.arrowColorButton:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.SETTINGS_GROUP_ARROW_COLOR or "Arrow Color", GetAccentColor(1, 0.82, 0, 1))
			BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC or "Click to change color", 1, 1, 1, true)
			BFL_Tooltip:AddLine(L.TOOLTIP_RIGHT_CLICK_INHERIT or "Right-click to inherit from Group", 0.6, 0.6, 0.6)
			BFL_Tooltip:Show()
		end)
		holder.arrowColorButton:SetScript("OnLeave", function()
			BFL_Tooltip:Hide()
		end)

		-- Small Icon overlay to indicate function
		-- Multiple shadows in 8 directions to simulate a full OUTLINE effect

		-- Helper to create a shadow texture
		local function CreateShadow(x, y)
			local shadow = holder.arrowColorButton:CreateTexture(nil, "OVERLAY")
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

		local icon = holder.arrowColorButton:CreateTexture(nil, "OVERLAY", nil, 7) -- Draw on top of all shadows (subLevel > 0)
		icon:SetSize(12, 12)
		icon:SetPoint("CENTER")

		-- Use flat icon for clean white look
		icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\arrow-down")
		icon:SetDesaturated(true) -- Remove original color (e.g. yellow) to allow pure white
		icon:SetVertexColor(1, 1, 1)
	end

	-- Count Color Button (New)
	if onCountColor then
		holder.countColorButton = CreateFrame("Button", nil, holder)
		holder.countColorButton.BFL_DarkNoButtonChrome = true
		holder.countColorButton:SetSize(28, 28)
		holder.countColorButton:SetPoint("RIGHT", rightOffset, 0)
		rightOffset = rightOffset - 35 -- Gap

		holder.countColorBorder = holder.countColorButton:CreateTexture(nil, "BACKGROUND")
		holder.countColorBorder:SetAllPoints(holder.countColorButton)
		holder.countColorBorder:SetColorTexture(0, 0, 0, 0)

		holder.countColorSwatch = holder.countColorButton:CreateTexture(nil, "ARTWORK")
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
		holder.countColorButton:SetScript("OnClick", function(self, button)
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
		holder.countColorButton:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.SETTINGS_GROUP_COUNT_COLOR or "Count Color", GetAccentColor(1, 0.82, 0, 1))
			BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC or "Click to change color", 1, 1, 1, true)
			BFL_Tooltip:AddLine(L.TOOLTIP_RIGHT_CLICK_INHERIT or "Right-click to inherit from Group", 0.6, 0.6, 0.6)
			BFL_Tooltip:Show()
		end)
		holder.countColorButton:SetScript("OnLeave", function()
			BFL_Tooltip:Hide()
		end)

		-- Text overlay "123"
		local text = holder.countColorButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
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
		holder.colorButton = CreateFrame("Button", nil, holder)
		holder.colorButton.BFL_DarkNoButtonChrome = true
		holder.colorButton:SetSize(28, 28)
		holder.colorButton:SetPoint("RIGHT", rightOffset, 0)
		rightOffset = rightOffset - 35

		holder.colorBorder = holder.colorButton:CreateTexture(nil, "BACKGROUND")
		holder.colorBorder:SetAllPoints(holder.colorButton)
		holder.colorBorder:SetColorTexture(0, 0, 0, 0)

		holder.colorSwatch = holder.colorButton:CreateTexture(nil, "ARTWORK")
		holder.colorSwatch:SetPoint("TOPLEFT", holder.colorButton, "TOPLEFT", 3, -3)
		holder.colorSwatch:SetPoint("BOTTOMRIGHT", holder.colorButton, "BOTTOMRIGHT", -3, 3)
		holder.colorSwatch:SetColorTexture(1, 0.82, 0)

		-- Removed highlight to prevent color distortion
		-- holder.colorButton:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		holder.colorButton:SetScript("OnClick", function()
			if onColor then
				onColor(holder.colorSwatch)
			end
		end)
		holder.colorButton:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.SETTINGS_GROUP_COLOR or "Group Color", GetAccentColor(1, 0.82, 0, 1))
			BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC or "Click to change color", 1, 1, 1, true)
			BFL_Tooltip:Show()
		end)
		holder.colorButton:SetScript("OnLeave", function()
			BFL_Tooltip:Hide()
		end)

		-- Text overlay "Abc" (Group Name)
		local nameIcon = holder.colorButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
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
			holder.arrowColorButton, holder.renameButton, holder.deleteButton }) do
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
			local line = holder:CreateTexture(nil, "BACKGROUND")
			line:SetPoint("BOTTOMLEFT", 26, 2)
			line:SetPoint("BOTTOMRIGHT", -7, 2)
			line:SetHeight(1)
			line:SetColorTexture(1, 1, 1, 0.24)
		else
			local profile = orderOptions.tagProfile
			if profile or orderOptions.ruleset then
				-- Keep the configured artwork above the row chrome in every skin.
				local iconFrame = CreateFrame("Frame", nil, holder)
				iconFrame:SetSize(16, 16)
				iconFrame:SetPoint("LEFT", holder.orderText, "RIGHT", 7, 0)
				iconFrame:SetFrameLevel(holder:GetFrameLevel() + 2)
				iconFrame.BFL_SkipSkin = true
				iconFrame.BFL_DarkManagedSubtree = true
				local icon = iconFrame:CreateTexture(nil, "OVERLAY")
				icon:SetAllPoints()
				if orderOptions.ruleset then
					BFL:GetModule("FriendsList"):SetForeverGroupIcon(icon, 16)
				else
					iconFrame:SetShown(profile.iconMode ~= "none" and BFL.ApplyIconProfile
						and BFL.ApplyIconProfile(icon, profile) == true)
				end
			end
			holder.nameText:SetPoint("LEFT", holder.orderText, "RIGHT", 29, 0)
			local typeLabel = holder:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontDisableSmall")
			typeLabel:SetPoint("RIGHT", holder, "RIGHT", -182, 0)
			typeLabel:SetWidth(90)
			typeLabel:SetJustifyH("RIGHT")
			typeLabel:SetWordWrap(false)
			typeLabel:SetText(orderOptions.typeLabel)
			holder.nameText:SetPoint("RIGHT", typeLabel, "LEFT", -8, 0)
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
-- CreateButton
-- ========================================
function Components:CreateButton(parent, text, onClick, tooltip)
	local button = CreateFrame("Button", nil, parent, self:GetActionButtonTemplate())
	button.BFL_SettingsActionButton = true
	button:SetSize(FIELD_WIDTH, 24)
	button:SetText(text)
	button.BFL_SettingDescriptions = tooltip and { tooltip }

	-- Apply BetterFriendlist styling
	button:SetNormalFontObject("BetterFriendlistFontNormal")
	button:SetHighlightFontObject("BetterFriendlistFontHighlight")
	button:SetDisabledFontObject("BetterFriendlistFontDisable")

	if onClick then
		button:SetScript("OnClick", onClick)
	end

	if tooltip then
		button:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(tooltip, nil, nil, nil, nil, true)
			BFL_Tooltip:Show()
		end)
		button:SetScript("OnLeave", function(self)
			BFL_Tooltip:Hide()
		end)
	end

	return button
end

-- ========================================
-- DOUBLE CHECKBOX ROW (Two columns, Dynamic)
-- ========================================
function Components:CreateDoubleCheckbox(parent, leftData, rightData)
	local holder = CreateFrame("Frame", nil, parent)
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

	-- Create Left Pair (Label + Checkbox)
	local leftLabel, leftCheck
	if leftData then
		leftLabel = holder:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
		leftLabel:SetJustifyH("LEFT")
		if wrap then leftLabel:SetWordWrap(true) end
		leftLabel:SetText(leftData.label)

		leftCheck = CreateFrame("CheckButton", nil, holder, template)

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

		leftCheck:SetChecked(leftData.initialValue)
		if leftData.disabled then leftCheck:Disable() end
		leftCheck:SetScript("OnClick", function(self)
			if leftData.callback then
				leftData.callback(self:GetChecked())
			end
		end)
		leftCheck:SetScript("OnEnter", function(self)
			if leftData.tooltipTitle then
				BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
				BFL_Tooltip:SetText(leftData.tooltipTitle, 1, 1, 1)
				if leftData.tooltipDesc then
					BFL_Tooltip:AddLine(leftData.tooltipDesc, 0.8, 0.8, 0.8, true)
				end
				BFL_Tooltip:Show()
			end
		end)
		leftCheck:SetScript("OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	-- Create Right Pair (Label + Checkbox)
	local rightLabel, rightCheck
	if rightData then
		rightLabel = holder:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
		rightLabel:SetJustifyH("LEFT")
		if wrap then rightLabel:SetWordWrap(true) end
		rightLabel:SetText(rightData.label)

		rightCheck = CreateFrame("CheckButton", nil, holder, template)

		if rightCheck.Text then
			rightCheck.Text:SetText("")
		end
		if rightCheck.SetText then
			rightCheck:SetText("")
		end
		local regions = { rightCheck:GetRegions() }
		for _, region in ipairs(regions) do
			if region:GetObjectType() == "FontString" then
				region:SetText("")
			end
		end

		rightCheck:SetChecked(rightData.initialValue)
		rightCheck:SetScript("OnClick", function(self)
			if rightData.callback then
				rightData.callback(self:GetChecked())
			end
		end)
		rightCheck:SetScript("OnEnter", function(self)
			if rightData.tooltipTitle then
				BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
				BFL_Tooltip:SetText(rightData.tooltipTitle, 1, 1, 1)
				if rightData.tooltipDesc then
					BFL_Tooltip:AddLine(rightData.tooltipDesc, 0.8, 0.8, 0.8, true)
				end
				BFL_Tooltip:Show()
			end
		end)
		rightCheck:SetScript("OnLeave", function()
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
	holder:SetScript("OnSizeChanged", function(self, width, height)
		-- Divide into two columns
		-- Left Checkbox at 50% width
		-- Right Checkbox at 100% width

		-- Position Left Pair
		if leftLabel and leftCheck then
			leftCheck:ClearAllPoints()
			-- Center of Left Column (width/2) -> Right Align relative to that center point?
			-- User wants alignment.
			-- If "Right" Checkbox is at Right Edge + Offset, Left Checkbox should be at Center + Offset?
			leftCheck:SetPoint("RIGHT", self, "LEFT", (width / 2) + CHECKBOX_X_OFFSET, 0)

			leftLabel:ClearAllPoints()
			leftLabel:SetPoint("LEFT", self, "LEFT", 0, 0)
			leftLabel:SetPoint("RIGHT", leftCheck, "LEFT", -CONTROL_GAP - CHECKBOX_X_OFFSET, 0)
		end

		-- Position Right Pair
		if rightLabel and rightCheck then
			rightCheck:ClearAllPoints()
			rightCheck:SetPoint("RIGHT", self, "RIGHT", CHECKBOX_X_OFFSET, 0)

			rightLabel:ClearAllPoints()
			rightLabel:SetPoint("LEFT", self, "LEFT", (width / 2) + (CONTROL_GAP * 2), 0)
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
	local holder = CreateFrame("Frame", nil, parent)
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
		leftLabel = holder:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
		leftLabel:SetJustifyH("LEFT")
		leftLabel:SetText(checkboxData.label)

		leftCheck = CreateFrame("CheckButton", nil, holder, template)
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
		leftCheck:SetScript("OnClick", function(self)
			if checkboxData.callback then
				checkboxData.callback(self:GetChecked())
			end
		end)
		leftCheck:SetScript("OnEnter", function(self)
			if checkboxData.tooltipTitle then
				BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
				BFL_Tooltip:SetText(checkboxData.tooltipTitle, 1, 1, 1)
				if checkboxData.tooltipDesc then
					BFL_Tooltip:AddLine(checkboxData.tooltipDesc, 0.8, 0.8, 0.8, true)
				end
				BFL_Tooltip:Show()
			end
		end)
		leftCheck:SetScript("OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	-- Right: Label + Dropdown (optional)
	local rightLabel, dropdown
	if dropdownData then
		rightLabel = holder:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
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

		dropdown:SetScript("OnEnter", function(self)
			if dropdownData.tooltipTitle then
				BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
				BFL_Tooltip:SetText(dropdownData.tooltipTitle, 1, 1, 1)
				if dropdownData.tooltipDesc then
					BFL_Tooltip:AddLine(dropdownData.tooltipDesc, 0.8, 0.8, 0.8, true)
				end
				BFL_Tooltip:Show()
			end
		end)
		dropdown:SetScript("OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	-- Dynamic Resizing Handler
	holder:SetScript("OnSizeChanged", function(self, width, height)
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

-- ========================================
-- INPUT BOX (Label Left, EditBox Right - Grid Aligned)
-- ========================================
function Components:CreateInput(parent, labelText, initialValue, callback, inputWidth, action)
	local holder = CreateFrame("Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder:SetHeight(COMPONENT_HEIGHT + 6 + (action and 28 or 0))
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Label
	local label = holder:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
	label:SetPoint("LEFT", 0, 0)
	label:SetJustifyH("LEFT")
	label:SetText(labelText)

	-- Input Box
	local inputBox = CreateFrame("EditBox", nil, holder, "InputBoxTemplate")
	inputBox:SetHeight(20)
	inputBox:SetAutoFocus(false)
	inputBox:SetFontObject("BetterFriendlistFontHighlight")

	if action then
		local button = self:CreateButton(holder, action.label, action.onClick)
		ResizeActionButton(button)
		button:SetPoint("TOPRIGHT", inputBox, "BOTTOMRIGHT", 0, -5)
	end
	local inputOffset = action and 14 or 0

	-- Store custom width for use in resize handler
	local customInputWidth = inputWidth

	-- Dynamic Resizing Handler
	holder:SetScript("OnSizeChanged", function(self, width, height)
		-- Use custom width if provided, otherwise standard alignment width
		local inputWidth = customInputWidth or FIXED_CONTROL_WIDTH

		inputBox:ClearAllPoints()
		inputBox:SetPoint("RIGHT", self, "RIGHT", 0, inputOffset)
		inputBox:SetWidth(inputWidth)

		label:ClearAllPoints()
		label:SetPoint("LEFT", self, "LEFT", 0, inputOffset)
		label:SetPoint("RIGHT", inputBox, "LEFT", -CONTROL_GAP, 0)
	end)

	-- Trigger initial layout
	if holder:GetWidth() > 0 then
		holder:GetScript("OnSizeChanged")(holder, holder:GetWidth(), holder:GetHeight())
	end

	inputBox:SetText(initialValue or "")

	inputBox:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
		if callback then
			callback(self:GetText(), self)
		end
	end)

	inputBox:SetScript("OnEscapePressed", function(self)
		self:SetText(initialValue or "") -- Reset on escape? Or just clear focus?
		self:ClearFocus()
	end)

	inputBox:SetScript("OnEditFocusLost", function(self)
		if callback then
			callback(self:GetText(), self)
		end
	end)

	holder.Label = label
	holder.Input = inputBox

	function holder:SetValue(value)
		initialValue = value or ""
		inputBox:SetText(initialValue)
	end

	holder.SetTooltip = function(_, title, desc)
		holder.BFL_SettingDescriptions = { desc or title }
		inputBox:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(title, 1, 1, 1)
			if desc then
				BFL_Tooltip:AddLine(desc, 0.8, 0.8, 0.8, true)
			end
			BFL_Tooltip:Show()
		end)
		inputBox:SetScript("OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	return holder
end

-- ========================================
-- LABEL / DESCRIPTION (Full Width or Grid Aligned)
-- ========================================
function Components:CreateLabel(parent, text, isSmall, color)
	local label = parent:CreateFontString(
		nil,
		"ARTWORK",
		isSmall and "BetterFriendlistFontHighlightSmall" or "BetterFriendlistFontHighlight"
	)
	label:SetPoint("LEFT", PADDING_LEFT, 0)
	label:SetPoint("RIGHT", -PADDING_RIGHT, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(true)
	label:SetText(text)

	if color then
		label:SetTextColor(color.r or 1, color.g or 1, color.b or 1, color.a or 1)
	end

	return label
end

function Components:CreateInstructionNotice(parent, titleText, steps)
	local notice = CreateFrame("Frame", nil, parent)
	notice.BFL_DarkManagedSubtree = true
	notice:SetPoint("LEFT", PADDING_LEFT, 0)
	notice:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	local surface = notice:CreateTexture(nil, "BACKGROUND")
	surface:SetAllPoints(notice)
	local accent = notice:CreateTexture(nil, "ARTWORK")
	accent:SetPoint("TOPLEFT")
	accent:SetPoint("BOTTOMLEFT")
	accent:SetWidth(2)

	local title = self:CreateLabel(notice, titleText)
	title:SetPoint("TOP", 0, -12)
	title:SetHeight(math.max(18, title:GetStringHeight()))

	local instructions = self:CreateLabel(notice, steps)
	instructions:SetPoint("TOP", title, "BOTTOM", 0, -8)
	instructions:SetJustifyV("TOP")
	local _, fontSize = instructions:GetFont()
	local _, lineBreaks = steps:gsub("\n", "")
	instructions:SetHeight((lineBreaks + 1) * ((fontSize or 12) + 3) + 5)
	notice:SetHeight(title:GetHeight() + instructions:GetHeight() + 32)
	notice.BFL_InstructionNotice = { surface = surface, accent = accent, title = title, instructions = instructions }
	return notice
end

-- ========================================
-- Export
-- ========================================
return Components
