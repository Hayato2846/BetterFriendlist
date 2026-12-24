-- Modules/IgnoreList.lua
-- Ignore List System Module
-- Manages the ignore list window, player selection, and unignore functionality

local ADDON_NAME, BFL = ...

-- Register Module
local IgnoreList = BFL:RegisterModule("IgnoreList", {})

-- ========================================
-- Module Dependencies
-- ========================================

-- No direct dependencies, uses global WoW API

-- ========================================
-- Local Variables
-- ========================================

-- ========================================
-- Public API
-- ========================================

-- Initialize (called from ADDON_LOADED)
function IgnoreList:Initialize()
	-- Nothing to initialize yet
end

function IgnoreList:ApplyTheme(frame)
	frame = frame or (BetterFriendsFrame and BetterFriendsFrame.IgnoreListWindow)
	if not frame then
		return false
	end

	local theme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or "blizzard"
	if theme == "dark" or theme == "custom" or theme == "atrocity" or theme == "msuf" then
		local engine = BFL:GetModule("SkinEngine")
		local DarkTheme = BFL:GetModule("DarkTheme")
		if engine and engine.IsActive and engine:IsActive() and DarkTheme and DarkTheme.SkinIgnoreList then
			DarkTheme:SkinIgnoreList(engine)
			return true
		end
	elseif theme == "elvui" then
		local ElvUISkin = BFL:GetModule("ElvUISkin")
		if ElvUISkin and ElvUISkin.SkinIgnoreListWindow then
			return ElvUISkin:SkinIgnoreListWindow(frame) == true
		end
	elseif theme == "ellesmereui" then
		local EllesmereUISkin = BFL:GetModule("EllesmereUISkin")
		if EllesmereUISkin and EllesmereUISkin.SkinIgnoreListWindow then
			return EllesmereUISkin:SkinIgnoreListWindow(frame) == true
		end
	end
	return theme == "blizzard"
end

-- Initialize Ignore List Window (FriendsIgnoreListMixin:OnLoad)
function IgnoreList:OnLoad(frame)
	-- Set up frame visuals matching Blizzard's InitializeFrameVisuals
	ButtonFrameTemplate_HidePortrait(frame)
	frame:SetTitle(IGNORE_LIST)
	local FriendsUI = BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.AnchorAuxiliaryWindow then
		FriendsUI:AnchorAuxiliaryWindow(frame, 0)
	end
	if frame.HookScript and not frame.BFL_IgnoreThemeHooked then
		frame.BFL_IgnoreThemeHooked = true
		frame:HookScript("OnShow", function(shownFrame)
			IgnoreList:ApplyTheme(shownFrame)
		end)
	end

	if frame.TopTileStreaks then
		frame.TopTileStreaks:Hide()
	end

	-- Position Inset (matching Blizzard's exact positioning)
	if frame.Inset then
		frame.Inset:ClearAllPoints()
		frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 11, -28)
		frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 36)
	end

	-- Position ScrollBox inside Inset (matching Blizzard's exact positioning)
	if frame.ScrollBox and frame.Inset then
		frame.ScrollBox:ClearAllPoints()
		frame.ScrollBox:SetPoint("TOPLEFT", frame.Inset, 5, -5)
		frame.ScrollBox:SetPoint("BOTTOMRIGHT", frame.Inset, -22, 2)
	end

	-- Localization Fix for Unignore Button
	if frame.UnignorePlayerButton then
		-- Use global string or fallback
		local action = frame.UnignorePlayerButton
		action:SetText(UNIGNORE or BFL.L.IGNORE_LIST_UNIGNORE)
		action:SetEnabled(false)
		action:HookScript("OnEnter", function(owner)
			if not self.selection then return end
			BFL_Tooltip:SetOwner(owner, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(BFL.L.IGNORE_LIST_UNIGNORE)
			BFL_Tooltip:AddLine(self.selection.label, 1, 1, 1)
			BFL_Tooltip:Show()
		end)
		action:HookScript("OnLeave", function() BFL_Tooltip:Hide() end)
		frame:HookScript("OnHide", function() self:ClearSelection() end)
	end

	self:UpdateIntegrations(frame)

	-- Classic: Use FauxScrollFrame approach
	if not BFL.HasModernScrollBox then
		-- BFL:DebugPrint("|cff00ffffIgnoreList:|r Using Classic FauxScrollFrame mode")
		self:InitializeClassicIgnoreList(frame)
		return
	end

	-- Retail: Initialize ScrollBox with element factory (exact Blizzard implementation)
	-- BFL:DebugPrint("|cff00ffffIgnoreList:|r Using Retail ScrollBox mode")
	local scrollBoxView = CreateScrollBoxListLinearView()
	scrollBoxView:SetElementFactory(function(factory, elementData)
		if elementData.header then
			factory(elementData.header)
		else
			factory("BetterIgnoreListButtonTemplate", function(button, data)
				IgnoreList:InitButton(button, data)
			end)
		end
	end)

	BFL.InitScrollBoxListWithScrollBar(frame.ScrollBox, frame.ScrollBar, scrollBoxView)
	self:ApplyTheme(frame)
end

-- Initialize Classic IgnoreList FauxScrollFrame
function IgnoreList:InitializeClassicIgnoreList(frame)
	self.classicIgnoreFrame = frame
	self.classicIgnoreButtonPool = {}
	self.classicIgnoreDataList = {}

	local BUTTON_HEIGHT = 16
	local NUM_BUTTONS = 15

	-- Create buttons for Classic mode
	for i = 1, NUM_BUTTONS do
		local button =
			CreateFrame("Button", "BetterIgnoreListButton" .. i, frame.Inset or frame, "BetterIgnoreListButtonTemplate")
		button:SetPoint("TOPLEFT", frame.Inset or frame, "TOPLEFT", 5, -((i - 1) * BUTTON_HEIGHT) - 5)
		button:SetPoint("RIGHT", frame.Inset or frame, "RIGHT", -27, 0)
		button:SetHeight(BUTTON_HEIGHT)
		button.classicIndex = i
		button:Hide()
		self.classicIgnoreButtonPool[i] = button
	end

	-- Create scroll bar
	local parent = frame.Inset or frame
	if not parent.ClassicScrollBar then
		-- Clean up old named scrollbar if exists
		if _G["BetterIgnoreScrollBar"] then
			_G["BetterIgnoreScrollBar"]:Hide()
			_G["BetterIgnoreScrollBar"] = nil
		end

		-- Use Standard UIPanelScrollBarTemplate
		local scrollBar = CreateFrame("Slider", "BetterIgnoreListScrollBar", parent, "UIPanelScrollBarTemplate")
		scrollBar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, -16)
		scrollBar:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 16)
		-- Adjust width slightly if needed, template usually handles it

		scrollBar:SetScript("OnValueChanged", function(self, value)
			IgnoreList:RenderClassicIgnoreButtons()
		end)

		-- Set value AFTER scripts are registered (Classic requirement)
		scrollBar:SetValue(0)

		parent.ClassicScrollBar = scrollBar
	end
end

-- Render Classic Ignore buttons
function IgnoreList:RenderClassicIgnoreButtons()
	if not self.classicIgnoreButtonPool then
		return
	end

	local dataList = self.classicIgnoreDataList or {}
	local numItems = #dataList
	local numButtons = #self.classicIgnoreButtonPool
	local offset = 0

	local parent = self.classicIgnoreFrame.Inset or self.classicIgnoreFrame
	if parent.ClassicScrollBar then
		offset = math.floor(parent.ClassicScrollBar:GetValue() or 0)
	end

	-- Update scroll bar range
	if parent.ClassicScrollBar then
		local maxValue = math.max(0, numItems - numButtons)
		parent.ClassicScrollBar:SetMinMaxValues(0, maxValue)
	end

	-- Render buttons
	for i, button in ipairs(self.classicIgnoreButtonPool) do
		local dataIndex = offset + i
		if dataIndex <= numItems then
			local elementData = dataList[dataIndex]
			if not elementData.header then
				self:InitButton(button, elementData)
				button:Show()
			else
				button:Hide()
			end
		else
			button:Hide()
		end
	end
end

-- Initialize a button in the ignore list (exact Blizzard implementation)
local function ReadTarget(kind, index)
	if not kind or type(index) ~= "number" or index < 1 then return end
	local id, name
	if kind == SQUELCH_TYPE_IGNORE then
		name = C_FriendList.GetIgnoreName(index)
		id = name
	elseif kind == SQUELCH_TYPE_BLOCK_INVITE then
		id, name = BNGetBlockedInfo(index)
		if BFL:IsSecret(id) or type(id) ~= "number" or id <= 0 then return end
	end
	if BFL:IsSecret(name) or type(name) ~= "string" or name == "" then return end
	local privacy = BFL.StreamerMode
	local label = name
	if kind == SQUELCH_TYPE_BLOCK_INVITE and privacy then
		label = privacy:GetRequestDisplayName(name)
	end
	return id, label
end

function IgnoreList:ClearSelection()
	self.selection = nil
	local frame = BetterFriendsFrame and BetterFriendsFrame.IgnoreListWindow
	if frame and frame.UnignorePlayerButton then frame.UnignorePlayerButton:SetEnabled(false) end
end

function IgnoreList:InitButton(button, elementData)
	button.index = elementData.index
	button.type = nil
	button.contactDisplayName = nil
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:SetScript("OnClick", function(clickedButton, mouseButton)
		BetterIgnoreListButton_OnClick(clickedButton, mouseButton)
	end)
	button:SetScript("OnEnter", function(enteredButton)
		IgnoreList:ShowContactMemoryTooltip(enteredButton)
	end)
	button:SetScript("OnLeave", function()
		if BFL_Tooltip then
			BFL_Tooltip:Hide()
		end
	end)

	local id, label = ReadTarget(elementData.squelchType, button.index)
	button.identity = id
	button.name:SetText(label or UNKNOWN)
	if id then
		button.type = elementData.squelchType
		button.contactDisplayName = label
	end

	local selectedSquelchType, selectedSquelchIndex = self:GetSelected()
	local selected = (selectedSquelchType == button.type) and (selectedSquelchIndex == button.index)
	self:SetButtonSelected(button, selected)
end

-- Native selection is shared with other windows. Only a BFL click is consent.
function IgnoreList:GetSelected()
	local choice = self.selection
	if choice then return choice.kind, choice.index end
end

function IgnoreList:SetButtonSelected(button, selected)
	if selected then
		button:LockHighlight()
	else
		button:UnlockHighlight()
	end
end

function IgnoreList:ShowContactMemoryTooltip(button)
	if not button or not button.type or not button.index then
		return
	end

	local ContactMemory = BFL:GetModule("ContactMemory")
	if not (ContactMemory and ContactMemory.IsEnabled and ContactMemory:IsEnabled()) then
		return
	end

	local tooltip = BFL.Tooltip or BFL_Tooltip
	if not tooltip then
		return
	end

	tooltip:SetOwner(button, "ANCHOR_RIGHT")
	tooltip:ClearLines()
	tooltip:SetText(button.contactDisplayName or UNKNOWN or "Unknown")
	local shown = ContactMemory:AddTooltipLinesForIgnore(tooltip, button.type, button.index)
	if not shown then
		tooltip:Hide()
	end
end

function IgnoreList:OpenContactMemoryMenu(button)
	if not button or not button.type or not button.index then
		return false
	end

	local ContactMemory = BFL:GetModule("ContactMemory")
	if not (ContactMemory and ContactMemory.IsEnabled and ContactMemory:IsEnabled()) then
		return false
	end

	local contactKey, displayName = ContactMemory:ResolveContactKeyFromIgnore(button.type, button.index)
	if not contactKey then
		return false
	end

	return ContactMemory:OpenMenu(button, contactKey, button.contactDisplayName or displayName, function()
		self:Update()
	end)
end

-- Update the ignore list display (exact Blizzard implementation)
function IgnoreList:Update()
	if not BetterFriendsFrame or not BetterFriendsFrame.IgnoreListWindow then
		return
	end

	local ignoreFrame = BetterFriendsFrame.IgnoreListWindow
	self:ClearSelection()
	self:UpdateIntegrations(ignoreFrame)

	-- Build data list for both modes
	local dataList = {}

	local numIgnores = C_FriendList.GetNumIgnores()

	if numIgnores and numIgnores > 0 then
		-- Only show header if there are actually ignored players
		if BFL.HasModernScrollBox then
			table.insert(dataList, { header = "BetterFriendsFrameIgnoredHeaderTemplate" })
		end

		for index = 1, numIgnores do
			table.insert(dataList, { squelchType = SQUELCH_TYPE_IGNORE, index = index })
		end
	end

	local numBlocks = BNGetNumBlocked()
	if numBlocks and numBlocks > 0 then
		if BFL.HasModernScrollBox then
			table.insert(dataList, { header = "BetterFriendsFrameBlockedInviteHeaderTemplate" })
		end
		for index = 1, numBlocks do
			table.insert(dataList, { squelchType = SQUELCH_TYPE_BLOCK_INVITE, index = index })
		end
	end

	-- Classic mode: Use simple list and render
	if not BFL.HasModernScrollBox then
		self.classicIgnoreDataList = dataList
		self:RenderClassicIgnoreButtons()
	else
		-- Retail mode: Use DataProvider
		local dataProvider = CreateDataProvider()
		for _, data in ipairs(dataList) do
			dataProvider:Insert(data)
		end
		BetterFriendsFrame.IgnoreListWindow.ScrollBox:SetDataProvider(
			dataProvider,
			ScrollBoxConstants.RetainScrollPosition
		)
	end

end

function IgnoreList:SelectSquelched(squelchType, index, expected)
	local oldSquelchType, oldSquelchIndex = self:GetSelected()
	self:ClearSelection()
	local id, label = ReadTarget(squelchType, index)
	if id and (not expected or id == expected) then
		self.selection = { kind = squelchType, index = index, id = id, label = label }
		BetterFriendsFrame.IgnoreListWindow.UnignorePlayerButton:SetEnabled(true)
	end

	local function UpdateButtonSelection(type, index, selected)
		local button = nil

		-- Classic mode: Manual iteration through button pool
		if not BFL.HasModernScrollBox then
			if self.classicIgnoreButtonPool then
				for _, btn in ipairs(self.classicIgnoreButtonPool) do
					if btn.type == type and btn.index == index then
						button = btn
						break
					end
				end
			end
		else
			-- Retail mode: Use FindFrameByPredicate
			button = BetterFriendsFrame.IgnoreListWindow.ScrollBox:FindFrameByPredicate(function(button, elementData)
				return elementData.squelchType == type and elementData.index == index
			end)
		end

		if button then
			self:SetButtonSelected(button, selected)
		end
	end

	if oldSquelchType then UpdateButtonSelection(oldSquelchType, oldSquelchIndex, false) end
	if self.selection then UpdateButtonSelection(squelchType, index, true) end
end

local function StillSelected(choice)
	if not choice or choice ~= IgnoreList.selection then return false end
	local id, label = ReadTarget(choice.kind, choice.index)
	return id == choice.id and label == choice.label
end

function IgnoreList:Unignore()
	local choice = self.selection
	if not StillSelected(choice) then self:Update(); return end
	StaticPopupDialogs.BFL_CONFIRM_UNIGNORE = {
		text = BFL.L.IGNORE_LIST_UNIGNORE .. "\n\n%s",
		button1 = BFL.L.IGNORE_LIST_UNIGNORE, button2 = BFL.L.BUTTON_CANCEL,
		OnAccept = function()
			if not StillSelected(choice) then return end
			self:ClearSelection()
			if choice.kind == SQUELCH_TYPE_IGNORE then
				C_FriendList.DelIgnoreByIndex(choice.index)
			elseif BFL.SetBNetBlocked then
				BFL.SetBNetBlocked(choice.id, false)
			end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		end,
		hideOnEscape = true, timeout = 0, whileDead = true,
	}
	StaticPopup_Show("BFL_CONFIRM_UNIGNORE", choice.label)
end

-- Toggle Ignore List Window visibility (FriendsIgnoreListMixin:ToggleFrame)
function IgnoreList:Toggle()
	local frame = BetterFriendsFrame
	if not frame or not frame.IgnoreListWindow then
		return
	end

	local FriendsUI = BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.AnchorAuxiliaryWindow then
		FriendsUI:AnchorAuxiliaryWindow(frame.IgnoreListWindow, 0)
	end
	frame.IgnoreListWindow:SetShown(not frame.IgnoreListWindow:IsShown())
	PlaySound(SOUNDKIT.IG_CHAT_EMOTE_BUTTON)
end

-- ========================================
-- Global XML Event Handlers
-- ========================================

function BetterIgnoreListButton_OnClick(button, mouseButton)
	local IgnoreList = BFL:GetModule("IgnoreList")
	if not IgnoreList then return end
	if mouseButton == "RightButton" then
		IgnoreList:SelectSquelched(nil)
		if button.identity and ReadTarget(button.type, button.index) == button.identity
			and IgnoreList:OpenContactMemoryMenu(button) then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		end
		return
	end

	if button.type and button.index and button.identity then
		IgnoreList:SelectSquelched(button.type, button.index, button.identity)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	end
end

function BetterIgnoreList_Unignore()
	local IgnoreList = BFL:GetModule("IgnoreList")
	if IgnoreList then
		IgnoreList:Unignore()
	end
end

function IgnoreList:UpdateIntegrations(frame)
	local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
	local gil = loaded and loaded("GlobalIgnoreList") or false
	local addon = _G.EnhanceQoL
	local eqol = addon and addon.db and addon.db.enableIgnore or false
	local button = frame.GlobalIgnoreListButton
	if button then
		button:SetShown(gil)
		button.bflMultiple = gil and eqol
		button.bflIntegrationLabel = button.bflMultiple and
			(BFL.L.IGNORE_LIST_GLOBAL_IGNORE_LIST .. " / " .. BFL.L.IGNORE_LIST_ENHANCEQOL_IGNORE) or nil
	end
	if frame.EnhanceQoLIgnoreButton then frame.EnhanceQoLIgnoreButton:SetShown(eqol and not (button and gil)) end
end

function BetterIgnoreList_ToggleGIL(owner)
	if owner and owner.bflMultiple then
		BFL.OpenSimpleContextMenu(owner, "BFLIgnoreIntegrations", {
			{ text = BFL.L.IGNORE_LIST_GLOBAL_IGNORE_LIST, func = function() BetterIgnoreList_ToggleGIL() end },
			{ text = BFL.L.IGNORE_LIST_ENHANCEQOL_IGNORE, func = function() BetterIgnoreList_ToggleEQOL() end },
		})
		return
	end
	-- 1. Try to toggle existing frame directly (Best way)
	local gilFrame = _G["GIL"]
	if gilFrame then
		gilFrame:SetShown(not gilFrame:IsShown())
		if gilFrame:IsShown() then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		else
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		end
		return
	end

	-- 2. If frame doesn't exist, try to load it via slash command
	local loaded = false
	if C_AddOns and C_AddOns.IsAddOnLoaded then
		loaded = C_AddOns.IsAddOnLoaded("GlobalIgnoreList")
	elseif IsAddOnLoaded then
		loaded = IsAddOnLoaded("GlobalIgnoreList")
	end

	if loaded then
		if SlashCmdList and SlashCmdList["GIGNORE"] then
			-- This creates the frame AND shows it
			SlashCmdList["GIGNORE"]("ui")
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		else
			if BFL then
				-- BFL:DebugPrint("BetterIgnoreList_ToggleGIL: GlobalIgnoreList loaded but SlashCmdList['GIGNORE'] is missing.")
			end
		end
	end
end

function BetterIgnoreList_ToggleEQOL()
	local eqolFrame = _G["EQOLIgnoreFrame"]
	if eqolFrame then
		eqolFrame:SetShown(not eqolFrame:IsShown())
		if eqolFrame:IsShown() then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		else
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		end
	end
end
