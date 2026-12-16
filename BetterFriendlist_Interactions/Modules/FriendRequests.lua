local _, namespace = ...
local BFL = namespace.BFL
local FriendsUI = BFL:GetModule("FriendsUI")
local ApplyAtlasTexture, ApplyThemedFontColor, GetL, MODERN_SCROLL_BOX_RIGHT_INSET =
	BFL.DeferredViewsSources.FriendRequests()
BFL.DeferredViewsSources.FriendRequests = nil

function FriendsUI:CreateRequestsView()
	if self.requestsInitialized or not (self.root and BFL.HasModernScrollBox) then
		return
	end
	local root = self.root
	local requests = root.RequestsFrame
	if not requests then
		requests = CreateFrame("Frame", nil, root, "BFLModernFriendRequestsTemplate")
		root.RequestsFrame = requests
	end
	local view = CreateScrollBoxListLinearView()
	view:SetElementFactory(function(factory, elementData)
		if elementData and elementData.headerText then
			factory("BFLModernFriendRequestHeaderTemplate", function(button, data)
				self:InitializeRequestHeader(button, data)
			end)
		elseif elementData and elementData.isSpacer then
			factory("BFLModernFriendRequestSpacerTemplate")
		else
			factory("BFLModernFriendRequestCardTemplate", function(button, data)
				self:InitializeRequestCard(button, data)
			end)
		end
	end)
	view:SetElementExtentCalculator(function(_, elementData)
		local function Scale(value)
			if TextSizeManager and TextSizeManager.GetScaledValue then
				return TextSizeManager:GetScaledValue(value)
			end
			return value
		end
		if elementData and elementData.headerText then
			return Scale(24)
		elseif elementData and elementData.isSpacer then
			return Scale(2)
		end
		return Scale(70)
	end)
	BFL.InitScrollBoxListWithScrollBar(requests.ScrollBox, requests.ScrollBar, view)
	self.requestsView = view
	self.requestsInitialized = true
	requests.EmptyLabel:SetText(GetL().FRIENDS_UI_REQUESTS_EMPTY or "No pending friend requests")
	local warning = requests.RealIDWarning
	local scrollableWarningText = warning.ScrollableWarningText
	local warningScrollBox = scrollableWarningText and scrollableWarningText.GetScrollBox and scrollableWarningText:GetScrollBox()
	if
		warningScrollBox
		and warning.ScrollBar
		and ScrollUtil
		and ScrollUtil.RegisterScrollBoxWithScrollBar
		and not warning.BFL_ScrollBoxRegistered
	then
		ScrollUtil.RegisterScrollBoxWithScrollBar(warningScrollBox, warning.ScrollBar)
		warning.BFL_ScrollBoxRegistered = true
	end
	if warningScrollBox and warningScrollBox.SetEdgeFadeLength then
		warningScrollBox:SetEdgeFadeLength(10)
	end
	local warningText = scrollableWarningText and scrollableWarningText.GetFontString and scrollableWarningText:GetFontString()
	warning.Text = warningText
	if warningText and warningText.SetJustifyH then
		warningText:SetJustifyH("CENTER")
	end
	if scrollableWarningText and scrollableWarningText.SetText then
		scrollableWarningText:SetText(
		SOCIAL_UI_FRIEND_REQUESTS_REAL_ID_WARNING
			or GetL().FRIENDS_UI_REAL_ID_WARNING
			or "Real ID requests reveal your real name."
		)
	end
	if warningText and warningText.SetTextColor then
		warningText:SetTextColor(1, 1, 1, 1)
	end
	ApplyAtlasTexture(warning.PlayerIcon, "friends-icon-addFriend", "Interface\\AddOns\\BetterFriendlist\\Icons\\user-plus.blp")
	ApplyAtlasTexture(warning.BattleNetIcon, "friends-icon-addFriend-logo-battleNet", "Interface\\AddOns\\BetterFriendlist\\Icons\\star.blp")
	warning.ContinueButton:SetText(CONTINUE or GetL().CONTINUE or "Continue")
	warning:EnableMouse(true)
	if warning.EnableMouseWheel then
		warning:EnableMouseWheel(true)
	end
	if not warning.BFL_OverlayLayoutHooked then
		warning.BFL_OverlayLayoutHooked = true
		warning:HookScript("OnShow", function()
			self:LayoutRealIDWarning()
		end)
	end
	warning.ContinueButton:SetScript("OnClick", function()
		if SetCVar then
			SetCVar("pendingInviteInfoShown", "1")
		end
		warning:Hide()
		self:LayoutRequestsFrame()
	end)
	local palette, themed = self:GetModernThemeColors()
	self:ApplyRealIDWarningTheme(palette, self.currentTheme)
	ApplyThemedFontColor(requests, requests.EmptyLabel, palette.disabledText, themed)
	ApplyThemedFontColor(warning, warning.Text, palette.text, themed)
	local elvUI = BFL:GetModule("ElvUISkin")
	if elvUI and elvUI.RefreshModernSkin then elvUI:RefreshModernSkin() end
	local eui = BFL:GetModule("EllesmereUISkin")
	if eui and eui.RefreshMainFrame then eui:RefreshMainFrame("friend-requests") end
end

function FriendsUI:LayoutRequestsFrame()
	local requests = self.root and self.root.RequestsFrame
	if not requests then return end
	requests.ScrollBox:ClearAllPoints()
	requests.ScrollBox:SetPoint("TOPLEFT", requests, "TOPLEFT", 0, 0)
	requests.ScrollBox:SetPoint("BOTTOMRIGHT", requests, "BOTTOMRIGHT", -MODERN_SCROLL_BOX_RIGHT_INSET, 0)
	self:AnchorModernScrollBar(requests.ScrollBar, requests.ScrollBox)
	self:LayoutRealIDWarning()
end

function FriendsUI:LayoutRealIDWarning()
	local requests = self.root and self.root.RequestsFrame
	local warning = requests and requests.RealIDWarning
	if not warning then
		return
	end

	-- Blizzard's 12.1 FriendRequestsListRealIDWarningTemplate is a DIALOG
	-- overlay. Keep the complete warning, including its BACKGROUND layer,
	-- above recycled request cards and their buttons.
	if warning.SetFrameStrata then
		warning:SetFrameStrata("DIALOG")
	end
	if warning.SetFrameLevel then
		local contentLevel = requests.GetFrameLevel and requests:GetFrameLevel() or 0
		for _, content in ipairs({ requests.ScrollBox, requests.ScrollBar }) do
			if content and content.GetFrameLevel then
				contentLevel = math.max(contentLevel, content:GetFrameLevel() or 0)
			end
		end
		warning:SetFrameLevel(contentLevel + 10)
	end
	if warning.Background then
		if warning.Background.SetDrawLayer then
			warning.Background:SetDrawLayer("BACKGROUND", 0)
		end
		warning.Background:Show()
	end
end
