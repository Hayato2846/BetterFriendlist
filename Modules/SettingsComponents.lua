-- SettingsComponents.lua
-- Reusable UI components for Settings panel

local ADDON_NAME, BFL = ...
BFL.SettingsComponents = {}

local Components = BFL.SettingsComponents
local L = BFL.L or BFL_L

local function BuildFrame(role, frameType, name, parent, template, create)
	if Components.BuildFrame then return Components:BuildFrame(role, frameType, name, parent, template, create) end
	if create then return create() end
	return CreateFrame(frameType, name, parent, template)
end

local function BuildRegion(role, parent, kind, name, layer, template, subLevel)
	if Components.BuildRegion then return Components:BuildRegion(role, parent, kind, name, layer, template, subLevel) end
	if kind == "FontString" then return parent:CreateFontString(name, layer, template) end
	return parent:CreateTexture(name, layer, template, subLevel)
end

local function BindBuildScript(frame, event, callback)
	if Components.BindBuildScript then return Components:BindBuildScript(frame, event, callback) end
	frame:SetScript(event, callback)
end

local function BindSlider(holder, initialValue, min, max, callback)
	local slider = holder.Slider
	holder.BFL_SliderValueChanged = nil
	slider.stepSize = nil
	slider:Init(initialValue, min, max, max - min, {})
	holder.BFL_SliderValueChanged = callback
	if slider.BFL_SettingsCallbackBound then return end
	slider.BFL_SettingsCallbackBound = true
	slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
		local onChange = holder.BFL_SliderValueChanged
		if onChange and not holder.isUpdatingStep then onChange(value) end
	end)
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
	local holder = BuildFrame("CreateHeader.holder", "Frame", nil, parent)
	holder.BFL_SettingsSectionHeader = true
	holder.BFL_LegacySectionKey = sectionKey
	holder:SetPoint("LEFT", 5, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)
	holder.text = BuildRegion("CreateHeader.holder.text", holder, "FontString", nil, "OVERLAY", "BetterFriendlistFontNormalLarge")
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
	local holder = BuildFrame("CreateCheckbox.holder", "Frame", nil, parent)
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
	local checkBox = BuildFrame("CreateCheckbox.checkBox", "CheckButton", nil, holder, template)
	checkBox.BFL_SettingsCheckboxBorderInset = CHECKBOX_X_OFFSET
	-- Default size for these templates is usually 26x26 or 30x29
	-- We anchor it to the RIGHT to ensure alignment across all indented items
	checkBox:SetPoint("RIGHT", holder, "RIGHT", CHECKBOX_X_OFFSET, 0)

	-- Label: Fills remaining space
	local label = BuildRegion("CreateCheckbox.label", holder, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
	label:SetPoint("LEFT", 0, 0)
	label:SetPoint("RIGHT", checkBox, "LEFT", -CONTROL_GAP - CHECKBOX_X_OFFSET, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(true)
	holder.BFL_WrappingCheckbox = label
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
	BindBuildScript(checkBox, "OnClick", function(self)
		callback(self:GetChecked())
	end)

	-- Clean tooltip handling
	BindBuildScript(checkBox, "OnEnter", function() end)
	BindBuildScript(checkBox, "OnLeave", function() end)

	holder.SetTooltip = function(_, title, desc)
		holder.BFL_SettingDescriptions = { desc or title }
		BindBuildScript(checkBox, "OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(title, 1, 1, 1)
			if desc then
				BFL_Tooltip:AddLine(desc, 0.8, 0.8, 0.8, true)
			end
			BFL_Tooltip:Show()
		end)
		BindBuildScript(checkBox, "OnLeave", function()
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
	elseif checkBox.Enable then
		checkBox:Enable()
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

	local holder = BuildFrame("CreateSlider.holder", "Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder.ControlWidth = controlWidth
	holder.BFL_ComparisonRange = { min, max, formatter }
	holder:SetHeight(COMPONENT_HEIGHT)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Label
	holder.Label = BuildRegion("CreateSlider.holder.Label", holder, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
	holder.Label:SetJustifyH("LEFT")
	holder.Label:SetText(labelText)

	-- Slider: Dynamic positioning
	holder.Slider = BuildFrame("CreateSlider.holder.Slider", "Slider", nil, holder, "MinimalSliderWithSteppersTemplate")
	holder.Slider:SetHeight(SLIDER_HEIGHT)
	holder.Slider:SetWidth((holder.ControlWidth or FIXED_CONTROL_WIDTH) - SLIDER_VALUE_WIDTH - SLIDER_VALUE_GAP)
	LayoutStepperSlider(holder.Slider)

	holder.ValueLabel = BuildRegion("CreateSlider.holder.ValueLabel", holder, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
	holder.ValueLabel:SetJustifyH("RIGHT")
	holder.ValueLabel:SetWidth(SLIDER_VALUE_WIDTH)
	holder.ValueLabel:SetText(formatter(initialValue))

	-- Dynamic Resizing Handler
	BindBuildScript(holder, "OnSizeChanged", function(self, width, height)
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

	BindSlider(holder, initialValue, min, max, function(value)
		callback(value)
		holder.ValueLabel:SetText(formatter(value))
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

	local dropdown = BuildFrame("modern-dropdown", "DropdownButton", nil, parent, nil, function()
		if BFL.CreateDropdown then return BFL.CreateDropdown(parent, nil, width, true) end
		return CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	end)
	if not self:IsModernDropdown(dropdown) then
		return nil
	end
	if self.TrackBuiltDropdown then self:TrackBuiltDropdown(dropdown) end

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
	local dropdownName
	local dropdown = BuildFrame("settings-legacy-dropdown", "Frame", nil, parent, nil, function()
		classicDropdownCounter = classicDropdownCounter + 1
		dropdownName = "BFLSettingsDropdown" .. classicDropdownCounter
		if BFL.CreateDropdown then
			return BFL.CreateDropdown(parent, dropdownName, 150, { forceLegacy = true })
		end
		return CreateFrame("Frame", dropdownName, parent, "UIDropDownMenuTemplate")
	end)
	dropdownName = dropdownName or dropdown:GetName()
	if Components.TrackBuiltDropdown then Components:TrackBuiltDropdown(dropdown) end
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
	local holder = BuildFrame("CreateDropdown.holder", "Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder.BFL_SettingChoices = entries and entries.labels
	holder.BFL_ComparisonChoices = entries
	holder.BFL_ComparisonIsSelected = isSelectedCallback
	holder.ControlWidth = controlWidth
	holder:SetHeight(COMPONENT_HEIGHT + 8) -- Dropdowns are taller
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Label
	local label = BuildRegion("CreateDropdown.label", holder, "FontString", nil, "OVERLAY", "BetterFriendlistFontHighlight")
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
	BindBuildScript(holder, "OnSizeChanged", function(self, width, height)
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
		BindBuildScript(dropdown, "OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(title, 1, 1, 1)
			if desc then
				BFL_Tooltip:AddLine(desc, 0.8, 0.8, 0.8, true)
			end
			BFL_Tooltip:Show()
		end)
		BindBuildScript(dropdown, "OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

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
	local spacer = BuildFrame("CreateSpacer.spacer", "Frame", nil, parent)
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
	local holder = BuildFrame("CreateButtonRow.holder", "Frame", nil, parent)
	holder.BFL_SearchLabels = { leftText, rightText }
	holder:SetHeight(COMPONENT_HEIGHT)
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	local template = self:GetActionButtonTemplate("UIPanelDynamicResizeButtonTemplate")
	local leftButton = BuildFrame("CreateButtonRow.leftButton", "Button", nil, holder, template)
	leftButton.BFL_SettingsActionButton = true
	leftButton:SetText(leftText)
	leftButton:SetNormalFontObject("BetterFriendlistFontNormalSmall")
	leftButton:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
	leftButton:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
	ResizeActionButton(leftButton, template)
	leftButton:SetPoint("LEFT", 20, 0)
	BindBuildScript(leftButton, "OnClick", leftCallback)
	holder.LeftButton = leftButton

	-- Right Button (if provided)
	if rightText and rightCallback then
		local rightButton = BuildFrame("CreateButtonRow.rightButton", "Button", nil, holder, template)
		rightButton.BFL_SettingsActionButton = true
		rightButton:SetText(rightText)
		rightButton:SetNormalFontObject("BetterFriendlistFontNormalSmall")
		rightButton:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
		rightButton:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
		ResizeActionButton(rightButton, template)
		rightButton:SetPoint("LEFT", leftButton, "RIGHT", 10, 0)
		BindBuildScript(rightButton, "OnClick", rightCallback)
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
-- CreateButton
-- ========================================
function Components:CreateButton(parent, text, onClick, tooltip)
	local button = BuildFrame("CreateButton.button", "Button", nil, parent, self:GetActionButtonTemplate())
	button.BFL_SettingsActionButton = true
	button:SetSize(FIELD_WIDTH, 24)
	button:SetText(text)
	button.BFL_SettingDescriptions = tooltip and { tooltip }

	-- Apply BetterFriendlist styling
	button:SetNormalFontObject("BetterFriendlistFontNormal")
	button:SetHighlightFontObject("BetterFriendlistFontHighlight")
	button:SetDisabledFontObject("BetterFriendlistFontDisable")

	if onClick then
		BindBuildScript(button, "OnClick", onClick)
	end

	if tooltip then
		BindBuildScript(button, "OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(tooltip, nil, nil, nil, nil, true)
			BFL_Tooltip:Show()
		end)
		BindBuildScript(button, "OnLeave", function(self)
			BFL_Tooltip:Hide()
		end)
	end

	return button
end

-- ========================================
-- INPUT BOX (Label Left, EditBox Right - Grid Aligned)
-- ========================================
function Components:CreateInput(parent, labelText, initialValue, callback, inputWidth, action)
	local holder = BuildFrame("CreateInput.holder", "Frame", nil, parent)
	holder.BFL_SearchLabels = { labelText }
	holder:SetHeight(COMPONENT_HEIGHT + 6 + (action and 28 or 0))
	holder:SetPoint("LEFT", PADDING_LEFT, 0)
	holder:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	-- Label
	local label = BuildRegion("CreateInput.label", holder, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
	label:SetPoint("LEFT", 0, 0)
	label:SetJustifyH("LEFT")
	label:SetText(labelText)

	-- Input Box
	local inputBox = BuildFrame("CreateInput.inputBox", "EditBox", nil, holder, "InputBoxTemplate")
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
	BindBuildScript(holder, "OnSizeChanged", function(self, width, height)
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

	BindBuildScript(inputBox, "OnEnterPressed", function(self)
		self:ClearFocus()
	end)

	local cancelling
	BindBuildScript(inputBox, "OnEscapePressed", function(self)
		cancelling = true
		self:SetText(initialValue or "")
		self:ClearFocus()
		cancelling = nil
	end)

	BindBuildScript(inputBox, "OnEditFocusLost", function(self)
		if cancelling then return end
		if callback then
			callback(self:GetText(), self)
		end
		-- Validators may clamp or otherwise normalize the displayed value.
		initialValue = self:GetText()
	end)

	holder.Label = label
	holder.Input = inputBox

	function holder:SetValue(value)
		initialValue = value or ""
		inputBox:SetText(initialValue)
	end

	holder.SetTooltip = function(_, title, desc)
		holder.BFL_SettingDescriptions = { desc or title }
		BindBuildScript(inputBox, "OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(title, 1, 1, 1)
			if desc then
				BFL_Tooltip:AddLine(desc, 0.8, 0.8, 0.8, true)
			end
			BFL_Tooltip:Show()
		end)
		BindBuildScript(inputBox, "OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	return holder
end

-- ========================================
-- LABEL / DESCRIPTION (Full Width or Grid Aligned)
-- ========================================
function Components:CreateLabel(parent, text, isSmall, color)
	local label = BuildRegion("CreateLabel.label", parent, "FontString",
		nil,
		"ARTWORK",
		isSmall and "BetterFriendlistFontHighlightSmall" or "BetterFriendlistFontHighlight"
	)
	label:SetPoint("LEFT", PADDING_LEFT, 0)
	label:SetPoint("RIGHT", -PADDING_RIGHT, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(true)
	label:SetText(text)
	label.BFL_WrappingNotice = PADDING_LEFT + PADDING_RIGHT

	if color then
		label:SetTextColor(color.r or 1, color.g or 1, color.b or 1, color.a or 1)
	end

	return label
end

function Components:CreateInstructionNotice(parent, titleText, steps)
	local notice = BuildFrame("CreateInstructionNotice.notice", "Frame", nil, parent)
	notice.BFL_DarkManagedSubtree = true
	notice:SetPoint("LEFT", PADDING_LEFT, 0)
	notice:SetPoint("RIGHT", -PADDING_RIGHT, 0)

	local surface = BuildRegion("CreateInstructionNotice.surface", notice, "Texture", nil, "BACKGROUND")
	surface:SetAllPoints(notice)
	local accent = BuildRegion("CreateInstructionNotice.accent", notice, "Texture", nil, "ARTWORK")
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
Components.GetEditorSources = function()
	return AttachDarkDropdownData, CHECKBOX_X_OFFSET, COLOR_SWATCH_BUTTON_SIZE, COMPONENT_HEIGHT,
		CONTROL_GAP, CreateClassicDropdown, DROPDOWN_MAX_HEIGHT, DROPDOWN_X_OFFSET, FIXED_CONTROL_WIDTH,
		GetDefaultDropdownFontObject, GetDropdownFontObject, GetResolvedFontFlags, L, LayoutStepperSlider,
		PADDING_LEFT, PADDING_RIGHT, SLIDER_HEIGHT, SLIDER_VALUE_WIDTH, SafeSetFont, BuildFrame, BuildRegion, BindBuildScript, BindSlider
end

return Components
