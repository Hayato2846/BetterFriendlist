local _, namespace = ...
local Components = namespace.BFL.SettingsComponents

-- Builders opt in per parent. A slot belongs to a widget role and template,
-- so a new entry can reuse the same native controls as the old entry.
local function Take(parent, role, template)
	local build = parent.BFL_SettingsBuild
	if not build or not build.active then return end
	local owner = parent.BFL_SettingsSlot
	if owner and owner.generation ~= build.generation then return end
	local slots = build.owners[parent]
	if not slots then
		slots = {}
		build.owners[parent] = slots
	end
	local key = role .. "/" .. (template or "")
	local bucket = slots[key]
	if not bucket then
		bucket = {}
		slots[key] = bucket
	end
	if bucket.generation ~= build.generation then
		bucket.generation, bucket.used = build.generation, 0
	end
	bucket.used = bucket.used + 1
	local slot = bucket[bucket.used]
	if not slot then
		slot = { scripts = {}, wrapped = {} }
		bucket[bucket.used] = slot
		build.slots[#build.slots + 1] = slot
	end
	slot.generation = build.generation
	return slot, build
end

local function ResetBindings(slot)
	wipe(slot.scripts)
	local widget = slot.widget
	widget.BFL_SearchLabels, widget.BFL_SettingDescriptions = nil, nil
	widget.BFL_SettingSlotRects, widget.BFL_SettingSlotCount = nil, nil
	widget.BFL_SettingIdentity, widget.BFL_SettingIdentities = nil, nil
	widget.BFL_SettingsExactSlots, widget.BFL_Comparison = nil, nil
	widget.BFL_ComparisonChoices, widget.BFL_ComparisonIsSelected = nil, nil
	widget.BFL_LegacyAvailable, widget.BFL_LegacyRoute, widget.BFL_LegacyAnchor = nil, nil, nil
	widget.BFL_SettingGuide, widget.BFL_SettingChoices, widget.BFL_SettingSlotControls = nil, nil, nil
	widget.BFL_SliderValueChanged = nil
end

local function Reuse(slot, widget)
	ResetBindings(slot)
	if slot.reset then slot.reset(widget) end
	widget:ClearAllPoints()
	widget:Show()
	return widget
end

function Components:BeginControlBuild(parent)
	local build = parent.BFL_SettingsBuild
	if not build then
		build = { owners = {}, slots = {}, generation = 0 }
		parent.BFL_SettingsBuild = build
	end
	build.generation = build.generation + 1
	build.active = true
end

function Components:FinishControlBuild(parent)
	local build = parent.BFL_SettingsBuild
	build.active = false
	for _, slot in ipairs(build.slots) do
		if slot.generation == build.generation then
			slot.active = true
		elseif slot.active then
			slot.active = false
			slot.widget:Hide()
			ResetBindings(slot)
			if slot.release then slot.release(slot.widget) end
		end
	end
end

function Components:BuildFrame(role, frameType, name, parent, template, create)
	local slot, build = Take(parent, role, template)
	if slot and slot.widget then
		local frame = slot.widget
		if frame:GetParent() ~= parent then frame:SetParent(parent) end
		if frame.BFL_SettingDisabled then
			frame.BFL_SettingDisabled = nil
			frame:SetAlpha(1)
		end
		if (frameType == "EditBox" or frameType == "CheckButton") and frame.Enable then
			frame:Enable()
		end
		return Reuse(slot, frame)
	end
	local frame
	if create then frame = create() else frame = CreateFrame(frameType, name, parent, template) end
	if slot then
		slot.widget = frame
		frame.BFL_SettingsBuild, frame.BFL_SettingsSlot = build, slot
	end
	return frame
end

function Components:BuildRegion(role, parent, kind, name, layer, template, subLevel)
	local slot = Take(parent, role, template)
	if slot and slot.widget then return Reuse(slot, slot.widget) end
	local region
	if kind == "FontString" then
		region = parent:CreateFontString(name, layer, template)
	else
		region = parent:CreateTexture(name, layer, template, subLevel)
	end
	if slot then
		slot.widget = region
	end
	return region
end

function Components:BindBuildScript(frame, event, callback)
	local slot = frame.BFL_SettingsSlot
	if not slot then
		frame:SetScript(event, callback)
		return
	end
	slot.scripts[event] = callback
	local wrapper = slot.wrapped[event]
	if not wrapper then
		wrapper = function(self, ...)
			local handler = slot.scripts[event]
			if handler then return handler(self, ...) end
		end
		slot.wrapped[event] = wrapper
	end
	if frame:GetScript(event) ~= wrapper then frame:SetScript(event, wrapper) end
end

local function ResetDropdownSelection(dropdown)
	local slot = dropdown.BFL_SettingsSlot
	-- SetupMenu updates selections immediately. Modern dropdown templates
	-- always need their original translator until a new binding replaces it.
	if dropdown.SetSelectionTranslator and slot.selectionTranslator then
		dropdown:SetSelectionTranslator(slot.selectionTranslator)
	end
	if dropdown.SetSelectionText then dropdown:SetSelectionText(slot.selectionText) end
end

local function ReleaseDropdown(dropdown)
	ResetDropdownSelection(dropdown)
	if dropdown.ClearMenuState then
		dropdown:ClearMenuState()
	else
		dropdown.initialize = nil
	end
	dropdown.isSelectedCallback, dropdown.onSelectionCallback = nil, nil
	dropdown.BFL_DarkDropdownData = nil
end

function Components:TrackBuiltDropdown(dropdown)
	local slot = dropdown.BFL_SettingsSlot
	if slot and not slot.reset then
		slot.selectionTranslator = dropdown.selectionTranslator
		slot.selectionText = dropdown.selectionFunc
		slot.release = ReleaseDropdown
		slot.reset = function(widget)
			ResetDropdownSelection(widget)
			local button = widget.SetEnabled and widget or widget.Button
			if button and button.SetEnabled then button:SetEnabled(true) end
		end
	end
end
