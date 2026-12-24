local _, namespace = ...
local BFL = namespace.BFL
local QuickJoin = BFL:GetModule("QuickJoin")
local BetterFriendlist_SortGroupMembers, CanRevealCensoredLFGSearchResult, GetLFGListIDFromGroupInfo,
	IsModernSocialUIActive = BFL.DeferredViewsSources.QuickJoinWindow()
BFL.DeferredViewsSources.QuickJoinWindow = nil

local function CanRevealCensoredLFGGroup(groupInfo)
	if not groupInfo or not groupInfo.lfgListCensored then
		return false
	end
	if groupInfo.canRevealCensoredLFG then
		return true
	end
	return CanRevealCensoredLFGSearchResult(GetLFGListIDFromGroupInfo(groupInfo))
end

function QuickJoin:UpdateRetailScrollBoxWidth()
	local scrollBoxContainer = self.retailScrollBoxContainer
	local scrollBar = self.retailScrollBar
	if not scrollBoxContainer or not scrollBar then
		return
	end

	scrollBoxContainer:ClearAllPoints()
	scrollBoxContainer:SetPoint("TOPLEFT", 4, -4)
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() then
		local rightInset = FriendsUI.GetModernScrollBoxRightInset and FriendsUI:GetModernScrollBoxRightInset() or 20
		scrollBoxContainer:SetPoint("BOTTOMRIGHT", -rightInset, 4)
		return
	end
	if scrollBar:IsShown() then
		scrollBoxContainer:SetPoint("BOTTOMRIGHT", -24, 4)
	else
		scrollBoxContainer:SetPoint("BOTTOMRIGHT", -4, 4)
	end
end

function QuickJoin:ApplyFriendsUIStyle()
	local modern = IsModernSocialUIActive()
	if self.retailScrollBoxView then
		if modern then
			self.retailScrollBoxView:SetPadding(10, 10, 6, 6, 3)
		else
			self.retailScrollBoxView:SetPadding(5, 5, 5, 5, 2)
		end
	end
	for _, entry in ipairs(self.entriesCache or {}) do
		entry.cachedHeight = nil
	end
	self:UpdateRetailScrollBoxWidth()
	if self.retailScrollBox and self.retailScrollBox.FullUpdate then
		pcall(self.retailScrollBox.FullUpdate, self.retailScrollBox, ScrollBoxConstants and ScrollBoxConstants.UpdateImmediately)
	end
end

function QuickJoin:InitializeClassicQuickJoin()
	local quickJoinFrame = BetterFriendsFrame.QuickJoinFrame
	if not quickJoinFrame then
		return
	end

	self.classicQuickJoinDataList = {}
	self.classicQuickJoinButtonPool = {}

	local CARD_HEIGHT = 72 -- Height of QuickJoin cards
	local NUM_CARDS = 5 -- Max visible cards

	-- Create content frame
	local contentFrame = quickJoinFrame.ContentInset or quickJoinFrame

	-- Create buttons for Classic mode
	for i = 1, NUM_CARDS do
		local button =
			CreateFrame("Button", "BetterQuickJoinCard" .. i, contentFrame, "BetterFriendlistQuickJoinCardTemplate")
		button:SetPoint("TOPLEFT", contentFrame, "TOPLEFT", 5, -((i - 1) * (CARD_HEIGHT + 2)) - 5)
		button:SetPoint("RIGHT", contentFrame, "RIGHT", -27, 0)
		button:SetHeight(CARD_HEIGHT)
		button.classicIndex = i
		button:Hide()
		self.classicQuickJoinButtonPool[i] = button
	end

	-- Create scroll bar
	if not contentFrame.ClassicScrollBar then
		-- CRITICAL: Do NOT use UIPanelScrollBarTemplate in Classic - it requires SetVerticalScroll method
		local scrollBar = CreateFrame("Slider", nil, contentFrame)
		scrollBar:SetPoint("TOPRIGHT", contentFrame, "TOPRIGHT", -4, -20)
		scrollBar:SetPoint("BOTTOMRIGHT", contentFrame, "BOTTOMRIGHT", -4, 20)
		scrollBar:SetWidth(16)
		scrollBar:SetOrientation("VERTICAL")
		scrollBar:SetMinMaxValues(0, 0)
		scrollBar:SetValueStep(1)
		scrollBar:SetObeyStepOnDrag(true)
		scrollBar:EnableMouseWheel(true)

		-- Create thumb texture
		local thumb = scrollBar:CreateTexture(nil, "OVERLAY")
		thumb:SetTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
		thumb:SetSize(18, 24)
		scrollBar:SetThumbTexture(thumb)

		scrollBar:SetScript("OnValueChanged", function(self, value)
			QuickJoin:RenderClassicQuickJoinCards()
		end)
		scrollBar:SetScript("OnMouseWheel", function(self, delta)
			self:SetValue(self:GetValue() - delta)
		end)
		scrollBar:SetValue(0)
		contentFrame.ClassicScrollBar = scrollBar
	end

	-- DataProvider placeholder for Classic
	self.dataProvider = {
		GetSize = function()
			return #QuickJoin.classicQuickJoinDataList
		end,
		Flush = function()
			wipe(QuickJoin.classicQuickJoinDataList)
		end,
		Insert = function(_, data)
			table.insert(QuickJoin.classicQuickJoinDataList, data)
		end,
		Enumerate = function()
			return pairs(QuickJoin.classicQuickJoinDataList)
		end,
	}
end

function QuickJoin:RenderClassicQuickJoinCards()
	if not self.classicQuickJoinButtonPool then
		return
	end

	local dataList = self.classicQuickJoinDataList or {}
	local numItems = #dataList
	local numButtons = #self.classicQuickJoinButtonPool
	local offset = 0

	local contentFrame = BetterFriendsFrame.QuickJoinFrame.ContentInset or BetterFriendsFrame.QuickJoinFrame
	if contentFrame.ClassicScrollBar then
		offset = math.floor(contentFrame.ClassicScrollBar:GetValue() or 0)
	end

	-- Update scroll bar range
	if contentFrame.ClassicScrollBar then
		local maxValue = math.max(0, numItems - numButtons)
		contentFrame.ClassicScrollBar:SetMinMaxValues(0, maxValue)
	end

	-- Render buttons
	for i, button in ipairs(self.classicQuickJoinButtonPool) do
		local dataIndex = offset + i
		if dataIndex <= numItems then
			local elementData = dataList[dataIndex]
			self:OnScrollBoxInitialize(button, elementData)
			button:Show()
		else
			button:Hide()
		end
	end
end

function QuickJoin:ScrollToGroup(guid)
	if not guid then
		return false
	end
	local scrollBox = self.retailScrollBox
	if scrollBox and scrollBox.ScrollToElementDataByPredicate then
		scrollBox:ScrollToElementDataByPredicate(function(elementData)
			return elementData and elementData.guid == guid
		end, ScrollBoxConstants and ScrollBoxConstants.AlignNearest, 0, true)
		return true
	end
	return false
end

function QuickJoin:UpdateButtonSelection(guid, selected)
	local button = self.selectedButtons[guid]
	if not button then return end
	if button.guid ~= guid or not button.entry or BFL:IsSecret(button.entry.guid) or button.entry.guid ~= guid then
		self.selectedButtons[guid] = nil
		return
	end
	if button.Selected then button.Selected:SetShown(selected) end
end

function QuickJoin:UpdateJoinButtonState()
	local frame = BetterFriendsFrame and BetterFriendsFrame.QuickJoinFrame
	if not frame then
		return
	end

	local button = frame.ContentInset and frame.ContentInset.JoinQueueButton
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() and FriendsUI:GetSelectedSection() == "quick_join" then
		button = FriendsUI.root and FriendsUI.root.BottomActionBar and FriendsUI.root.BottomActionBar.AddFriendButton or button
	end
	if not button then
		return
	end
	button:SetText(JOIN_QUEUE or "Join Queue")

	if FriendsUI and FriendsUI.AreFriendsDisabled and FriendsUI:AreFriendsDisabled() then
		button:Disable()
		button.tooltip = ADDING_FRIENDS_DISABLED
		return
	end

	-- Check if in group
	if IsInGroup(LE_PARTY_CATEGORY_HOME) then
		button:Disable()
		button.tooltip = QUICK_JOIN_ALREADY_IN_PARTY
		return
	end

	-- Check if group selected
	if not self.selectedGUID then
		button:Disable()
		button.tooltip = nil
		return
	end

	-- Check if group still exists
	local groupInfo = self:GetGroupInfo(self.selectedGUID)
	if not groupInfo then
		button:Disable()
		button.tooltip = nil
		return
	end

	if InCombatLockdown() then
		button:Disable()
		button.tooltip = BFL.L.MENU_COMBAT_LOCKED
		button:SetText(BFL.L.MENU_COMBAT_LOCKED)
		return
	end

	-- Enable button
	button:Enable()
	button.tooltip = nil

	-- Set button text based on activity type
	if groupInfo.lfgListInfo then
		button:SetText(SIGN_UP)
	else
		button:SetText(JOIN_QUEUE)
	end
end

function QuickJoin:OpenContextMenu(guid, anchorFrame)
	if not guid then
		return
	end

	local groupInfo = self:GetGroupInfo(guid)
	if not groupInfo or not groupInfo.members or #groupInfo.members == 0 then
		return
	end

	-- Sort members to ensure the most relevant one is first (Friend/Leader)
	-- This mirrors Blizzard's behavior of showing the context menu for the primary friend
	BetterFriendlist_SortGroupMembers(groupInfo.members)

	-- Get first member (leader/friend) for context
	if not groupInfo.members[1] then
		return
	end
	local leaderInfo = groupInfo.members[1]
	if not leaderInfo then
		return
	end

	-- Create context menu
	local createContextMenu = BFL.CreateContextMenu
	if not createContextMenu then
		return
	end
	createContextMenu(anchorFrame, function(owner, rootDescription)
		-- Title: Leader name
		rootDescription:CreateTitle(leaderInfo.name or UNKNOWN)

		if CanRevealCensoredLFGGroup(groupInfo) then
			rootDescription:CreateButton(CENSORED_LFG_GROUP_SHOW or SHOW or "Show", function()
				self:RevealCensoredGroup(guid)
			end)
		end

		-- Whisper button
		rootDescription:CreateButton(WHISPER, function()
			if leaderInfo.playerLink then
				local link, text = LinkUtil.SplitLink(leaderInfo.playerLink)
				if BFL and BFL.SecureSetItemRef then
					BFL:SecureSetItemRef(link, text, "LeftButton")
				else
					SetItemRef(link, text, "LeftButton")
				end
			end
		end)
	end)
end

local FriendsUI = BFL:GetModule("FriendsUI")
local function SafeShow(frame, shown)
	if frame then frame:SetShown(shown) end
end

function FriendsUI:ApplyModernQuickJoinGeometry(sectionID, rightInset)
	local quickJoinFrame = BetterFriendsFrame and BetterFriendsFrame.QuickJoinFrame
	local contentInset = quickJoinFrame and quickJoinFrame.ContentInset
	if not contentInset then
		return
	end
	local modernQuickJoin = sectionID == "quick_join"
	contentInset:ClearAllPoints()
	contentInset:SetAllPoints(quickJoinFrame)
	contentInset:SetAlpha(1)
	SafeShow(contentInset.Bg, not modernQuickJoin)
	SafeShow(contentInset.NineSlice, not modernQuickJoin)
	local joinButton = contentInset.JoinQueueButton
	if joinButton then
		joinButton:SetShown(not modernQuickJoin)
	end
	if contentInset.ScrollBoxContainer then
		contentInset.ScrollBoxContainer:ClearAllPoints()
		contentInset.ScrollBoxContainer:SetPoint("TOPLEFT", contentInset, "TOPLEFT", 0, 0)
		contentInset.ScrollBoxContainer:SetPoint("BOTTOMRIGHT", contentInset, "BOTTOMRIGHT", -(rightInset or 18), 0)
	end
end

function FriendsUI:RestoreLegacyQuickJoinGeometry()
	local quickJoinFrame = BetterFriendsFrame and BetterFriendsFrame.QuickJoinFrame
	local contentInset = quickJoinFrame and quickJoinFrame.ContentInset
	if not contentInset then
		return
	end
	contentInset:ClearAllPoints()
	contentInset:SetPoint("TOPLEFT", quickJoinFrame, "TOPLEFT", 0, 80)
	contentInset:SetPoint("BOTTOMRIGHT", quickJoinFrame, "BOTTOMRIGHT", 0, 0)
	contentInset:SetAlpha(1)
	SafeShow(contentInset.Bg, true)
	SafeShow(contentInset.NineSlice, true)
	SafeShow(contentInset.JoinQueueButton, true)
	if contentInset.ScrollBoxContainer then
		contentInset.ScrollBoxContainer:ClearAllPoints()
		contentInset.ScrollBoxContainer:SetPoint("TOPLEFT", contentInset, "TOPLEFT", 4, -4)
		contentInset.ScrollBoxContainer:SetPoint("BOTTOMRIGHT", contentInset, "BOTTOMRIGHT", -24, 4)
	end
end

function FriendsUI:ApplyQuickJoinControlTheme(quickJoin, theme, palette, themed)
	local content = quickJoin.ContentInset
	if not content then return end
	theme.Controls(palette, themed, content.JoinQueueButton)
	theme.Font(content, content.NoGroupsText, palette.disabledText, themed)
end
