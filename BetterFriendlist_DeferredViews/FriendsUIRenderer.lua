local _, namespace = ...
local BFL = namespace.BFL
local FriendsUI = BFL:GetModule("FriendsUI")
local ApplyAtlasTexture, ApplyModernAtlasColor, ApplyModernControlTheme, ApplyTextureColor,
		ApplyThemedFontColor, AreFriendsDisabled, GetDB, GetL, IsLayoutFrame, MODERN_BLIZZARD_THEME_COLORS,
		MODERN_SCROLL_BOX_RIGHT_INSET, OpaqueThemeColor, RestoreFrameState, SECTION_BY_ID, STYLE_LEGACY, SafeShow,
		SetTextureDesaturated = BFL.DeferredViewsSources.FriendsUI()
BFL.DeferredViewsSources.FriendsUI = nil

local function GetPortraitHeaderInset()
	return BFL.IsThemeAvatarHidden and BFL:IsThemeAvatarHidden() and 9 or 65
end

local function GetStatusDropdownInset()
	if BFL.IsThemeAvatarHidden and BFL:IsThemeAvatarHidden() and BFL:GetEffectiveTheme() == "ellesmereui" then
		-- The dark contact surface starts four units inside the window; this bar
		-- starts one unit outside it. Align their visible left edges.
		return 5
	end
	return GetPortraitHeaderInset()
end

local MODERN_SCROLL_BAR_WIDTH = 8

local MODERN_TOP_CONTROL_HEIGHT = 29

local MODERN_THEMED_MENU_BUTTON_SIZE = 29

local STYLE_BUTTON_RUNTIME_SCRIPTS = {
	"OnClick",
	"OnEnter",
	"OnLeave",
}

local function CopyButtonRuntimeState(source, target)
	if not (source and target) then
		return
	end
	if source.GetText and target.SetText then
		target:SetText(source:GetText() or "")
	end
	if source.IsEnabled and target.SetEnabled then
		target:SetEnabled(source:IsEnabled())
	end
	if source.IsShown and target.SetShown then
		target:SetShown(source:IsShown())
	end
	target.tooltip = source.tooltip
end

local function EnsureModernActionButton(owner, key, templateName)
	if not (owner and owner[key]) then
		return nil
	end
	local legacyKey = "BFL_Legacy" .. key
	local modernKey = "BFL_Modern" .. key
	if not owner[legacyKey] then
		owner[legacyKey] = owner[key]
	end
	local legacyButton = owner[legacyKey]
	local modernButton = owner[modernKey]
	if not modernButton then
		templateName = templateName or "SharedButtonTemplate"
		local ok, created = pcall(CreateFrame, "Button", nil, legacyButton:GetParent(), templateName)
		if not ok or not created then
			return legacyButton
		end
		modernButton = created
		modernButton.BFL_TemplateName = templateName
		modernButton.BFL_TemplateScripts = {}
		for _, scriptType in ipairs(STYLE_BUTTON_RUNTIME_SCRIPTS) do
			modernButton.BFL_TemplateScripts[scriptType] = modernButton:GetScript(scriptType)
		end
		modernButton:SetID(legacyButton:GetID() or 0)
		if modernButton.SetMotionScriptsWhileDisabled then
			modernButton:SetMotionScriptsWhileDisabled(true)
		end
		owner[modernKey] = modernButton
	end

	-- Scripts can be installed by modules after XML OnLoad. Refresh them on every
	-- style application so the runtime Modern proxy never keeps stale handlers.
	for _, scriptType in ipairs(STYLE_BUTTON_RUNTIME_SCRIPTS) do
		local legacyScript = legacyButton:GetScript(scriptType)
		local templateScript = modernButton.BFL_TemplateScripts and modernButton.BFL_TemplateScripts[scriptType]
		-- Only the application click handler belongs to BFL; hover scripts must
		-- stay with the concrete visual template that owns the button.
		modernButton:SetScript(scriptType, scriptType == "OnClick" and (legacyScript or templateScript) or templateScript)
	end
	CopyButtonRuntimeState(owner[key], modernButton)
	legacyButton:Hide()
	owner[key] = modernButton
	return modernButton
end

local function RestoreLegacyActionButton(owner, key)
	if not owner then
		return nil
	end
	local legacyButton = owner["BFL_Legacy" .. key]
	local modernButton = owner["BFL_Modern" .. key]
	if not legacyButton then
		return owner[key]
	end
	if modernButton then
		CopyButtonRuntimeState(modernButton, legacyButton)
		modernButton:Hide()
	end
	owner[key] = legacyButton
	return legacyButton
end

local function ConfigureModernRaidInfoButton(button, legacyButton)
	if not button then
		return
	end

	local label = RAID_INFO
	if (not label or label == "") and legacyButton and legacyButton.GetText then
		label = legacyButton:GetText()
	end
	if label and label ~= "" then
		button:SetText(label)
	end
	button:Show()
end

local function ConfigureModernReadyCheckButton(button, legacyButton)
	if not button then
		return
	end

	if not button.Icon then
		local icon = button:CreateTexture(nil, "ARTWORK")
		icon:SetPoint("CENTER")
		button.Icon = icon
	end
	button.Icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\user-check.blp")
	button.Icon:SetSize(14, 14)
	button:SetText("")

	-- Keep SquareIconButtonTemplate's native hover behavior, then layer the
	-- established Ready Check tooltip behavior on top.
	button.BFL_ReadyCheckTooltipOnEnter = legacyButton and legacyButton:GetScript("OnEnter") or nil
	button.BFL_ReadyCheckTooltipOnLeave = legacyButton and legacyButton:GetScript("OnLeave") or nil
	if not button.BFL_ReadyCheckTooltipHooked then
		button:HookScript("OnEnter", function(self)
			if self.BFL_ReadyCheckTooltipOnEnter then
				self:BFL_ReadyCheckTooltipOnEnter()
			end
		end)
		button:HookScript("OnLeave", function(self)
			if self.BFL_ReadyCheckTooltipOnLeave then
				self:BFL_ReadyCheckTooltipOnLeave()
			end
		end)
		button.BFL_ReadyCheckTooltipHooked = true
	end
	if not button.BFL_ReadyCheckIconStateHooked then
		local function refreshIconState(readyCheckButton)
			if FriendsUI.RefreshModernReadyCheckIconColor then
				FriendsUI:RefreshModernReadyCheckIconColor(readyCheckButton)
			end
		end
		button:HookScript("OnEnable", refreshIconState)
		button:HookScript("OnDisable", refreshIconState)
		button.BFL_ReadyCheckIconStateHooked = true
	end
end

-- Store anchors inline so each control needs only one persistent layout record.
local function AddLayoutPoints(state, object, count, offset)
	for point = 1, count do
		local index = offset + (point - 1) * 5
		state[index], state[index + 1], state[index + 2], state[index + 3], state[index + 4] = object:GetPoint(point)
	end
end

local function CaptureRegionState(region)
	if not (region and region.GetNumPoints and region.GetPoint) then
		return nil
	end
	local count = region:GetNumPoints()
	local font, size, flags
	if region.GetFont then
		font, size, flags = region:GetFont()
	end
	local state = {
		region, region.GetWidth and region:GetWidth(), region.GetHeight and region:GetHeight(),
		region.IsShown and region:IsShown(), region.GetAlpha and region:GetAlpha(),
		font, size, flags, region.GetJustifyH and region:GetJustifyH(), region.GetJustifyV and region:GetJustifyV(), count,
	}
	AddLayoutPoints(state, region, count, 12)
	return state
end

local function RestoreRegionState(state)
	local region, width, height, shown, alpha, font, size, flags, justifyH, justifyV, count = unpack(state, 1, 11)
	region:ClearAllPoints()
	for index = 12, 11 + count * 5, 5 do
		region:SetPoint(unpack(state, index, index + 4))
	end
	if width and height and width > 0 and height > 0 and region.SetSize then
		region:SetSize(width, height)
	end
	if font and region.SetFont then
		region:SetFont(font, size, flags)
	end
	if justifyH and region.SetJustifyH then region:SetJustifyH(justifyH) end
	if justifyV and region.SetJustifyV then region:SetJustifyV(justifyV) end
	if alpha ~= nil and region.SetAlpha then region:SetAlpha(alpha) end
	if shown ~= nil and region.SetShown then region:SetShown(shown) end
end

local function ApplyModernSearchBoxVisual(searchBox)
	if not searchBox then
		return
	end
	local _, themed = FriendsUI:GetModernThemeColors()

	-- Guild and Who historically added a second character-select search atlas
	-- on top of SearchBoxTemplate. Keep only the same chrome Friends uses.
	SafeShow(searchBox.Backdrop, false)
	for _, key in ipairs({ "Left", "Middle", "Right" }) do
		SafeShow(searchBox[key], true)
	end
	if searchBox.searchIcon then
		if BFL.SetTextureOrAtlas then
			-- SearchBoxTemplate explicitly uses useAtlasSize=false. The general
			-- icon helper uses true and would expand this atlas to its native
			-- dimensions instead of the intended 10 x 10 search glyph.
			BFL.SetTextureOrAtlas(
				searchBox.searchIcon,
				"common-search-magnifyingglass",
				"Interface\\AddOns\\BetterFriendlist\\Icons\\search",
				false
			)
		else
			searchBox.searchIcon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\search")
		end
		searchBox.searchIcon:ClearAllPoints()
		searchBox.searchIcon:SetSize(10, 10)
		searchBox.searchIcon:SetPoint("LEFT", searchBox, "LEFT", themed and 3 or 1, -1)
	end

	if searchBox.Instructions then
		searchBox.Instructions:SetFontObject("BetterFriendlistFontDisable")
		searchBox.Instructions:SetJustifyH("LEFT")
		searchBox.Instructions:SetMaxLines(1)
		searchBox.Instructions:ClearAllPoints()
		searchBox.Instructions:SetPoint("LEFT", searchBox, "LEFT", themed and 19 or 16, -1)
		searchBox.Instructions:SetPoint("RIGHT", searchBox, "RIGHT", -20, -1)
	end

	-- Reapply the shared BFL edit-box surface after the legacy overlay was
	-- removed. SkinEditBox is a no-op when the dark theme is inactive.
	local SkinEngine = BFL:GetModule("SkinEngine")
	if SkinEngine and SkinEngine.SkinEditBox then
		SkinEngine:SkinEditBox(searchBox)
	end
end

local function CaptureFrameState(frame)
	if not IsLayoutFrame(frame) then
		return nil
	end
	local count = frame:GetNumPoints()
	local state = {
		frame, frame:GetParent(), frame:GetWidth(), frame:GetHeight(),
		frame:IsShown(), frame:GetAlpha(), frame:GetFrameLevel(), count,
	}
	AddLayoutPoints(state, frame, count, 9)
	return state
end

local function CaptureLegacyWhoLayout(state, who)
	if not who then
		return
	end
	state.frames.WhoFrame = CaptureFrameState(who)
	local frames = {
		["who.scrollBox"] = who.ScrollBox,
		["who.scrollBar"] = who.ScrollBar,
		["who.editBox"] = who.EditBox,
		["who.listInset"] = who.ListInset,
		["who.nameHeader"] = who.NameHeader,
		["who.columnDropdown"] = who.ColumnDropdown,
		["who.levelHeader"] = who.LevelHeader,
		["who.classHeader"] = who.ClassHeader,
		["who.refreshButton"] = who.WhoButton,
		["who.addFriendButton"] = who.AddFriendButton,
		["who.groupInviteButton"] = who.GroupInviteButton,
	}
	for key, frame in pairs(frames) do
		state.frames[key] = CaptureFrameState(frame)
	end
	local regions = {
		["who.searchIcon"] = who.EditBox and who.EditBox.searchIcon,
		["who.searchInstructions"] = who.EditBox and who.EditBox.Instructions,
		["who.searchBackdrop"] = who.EditBox and who.EditBox.Backdrop,
		["who.totals"] = who.ListInset and who.ListInset.Totals,
	}
	for key, region in pairs(regions) do
		state.regions[key] = CaptureRegionState(region)
	end
end

function FriendsUI:EnsureLegacyNavigation(frame)
	local header = frame and frame.FriendsTabHeader
	if not header or header.Tab1 then return end

	local L = GetL()
	local topLabels = {
		L.TAB_FRIENDS or FRIENDS, L.CONTACTS_RECENT_ALLIES_TAB_NAME or CONTACTS_RECENT_ALLIES_TAB_NAME,
		L.RECRUIT_A_FRIEND or RECRUIT_A_FRIEND, L.GUILD_TAB_TITLE or GUILD,
	}
	local bottomLabels = { CONTACTS_TAB_TITLE, WHO, RAID, QUICK_JOIN }
	for index = 1, 4 do
		local tab = CreateFrame("Button", "BetterFriendsFrameTab" .. index, header, "BFLLegacyTopTabTemplate")
		tab:SetID(index)
		tab:SetText(topLabels[index])
		header["Tab" .. index] = tab

		local bottomTab = CreateFrame("Button", "BetterFriendsFrameBottomTab" .. index, frame, "BFLLegacyBottomTabTemplate")
		bottomTab:SetID(index)
		bottomTab:SetText(bottomLabels[index])
		local previous = frame["BottomTab" .. (index - 1)]
		if previous then
			bottomTab:SetPoint("LEFT", previous, "RIGHT", -15, 0)
		else
			bottomTab:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 5, -30)
		end
		frame["BottomTab" .. index] = bottomTab
	end
	BetterFriendsFrame_UpdateQuickJoinTab()
	BetterFriendsFrame_UpdateRaidTabState()
end

function FriendsUI:EnsureLegacyHeaderControls(frame)
	self:EnsureLegacyNavigation(frame)
	local bnet = frame and frame.FriendsTabHeader and frame.FriendsTabHeader.BattlenetFrame
	if bnet then
		local contacts = bnet.ContactsMenuButton
		if not contacts then
			contacts = CreateFrame("DropdownButton", nil, bnet, "BFLLegacyContactsMenuButtonTemplate")
			bnet.ContactsMenuButton = contacts
			contacts:SetPoint("LEFT", bnet, "RIGHT", 2, 0)
			local settings = CreateFrame("DropdownButton", nil, bnet, "BFLLegacySettingsButtonTemplate")
			bnet.SettingsButton = settings
			settings:SetPoint("LEFT", contacts, "RIGHT", 2, 0)
		end
		contacts:Show()
		bnet.SettingsButton:Show()
	end
	local header = frame and frame.FriendsTabHeader
	if not header or not header.SearchBox or header.SecondarySortDropdown then return end
	local previous = header.SearchBox
	local fields = { "QuickFilterDropdown", "PrimarySortDropdown", "SecondarySortDropdown" }
	for _, field in ipairs(fields) do
		local dropdown = header[field]
		if not dropdown then
			dropdown = CreateFrame("DropdownButton", nil, header, "BFLLegacyHeaderDropdownTemplate")
			header[field] = dropdown
			self:ReleaseHeaderMenuWhenHidden(dropdown)
			dropdown:SetPoint("LEFT", previous, "RIGHT", 5, 0)
		end
		previous = dropdown
	end
end

function FriendsUI:ApplyLegacyWindowChrome(frame)
	local portrait = frame.WindowPortrait
	if not portrait then return end
	if not frame.Inset.LegacyArt then
		local art = CreateFrame("Frame", nil, frame.Inset, "BFLLegacyInsetArtTemplate")
		frame.Inset.LegacyArt, frame.Inset.Bg, frame.Inset.NineSlice = art, art.Bg, art.NineSlice
	end
	frame.Inset.LegacyArt:Show()
	frame.PortraitButton, frame.PortraitIcon, frame.PortraitMask = portrait, portrait.Icon, portrait.Mask
	portrait:SetParent(frame)
	portrait:SetFrameStrata(frame:GetFrameStrata())
	portrait:SetFrameLevel(frame:GetFrameLevel() + 20)
	portrait:ClearAllPoints()
	portrait:SetPoint("TOPLEFT", frame, "TOPLEFT", -5, 7)
	portrait:SetSize(60, 60)
	portrait.Icon:SetSize(60, 60)
	portrait.Mask:SetSize(60, 60)
	if portrait.BFL_ModernSquarePortrait then
		portrait.Icon:AddMaskTexture(portrait.Mask)
		portrait.BFL_ModernSquarePortrait = nil
	end
	portrait.Icon:Show()
	portrait.Mask:Show()
	portrait:Show()
	local corner = frame.NineSlice and frame.NineSlice.TopLeftCorner
	if corner then BFL.SetTextureOrAtlas(corner, "UI-Frame-PortraitMetal-CornerTopLeft", nil, true) end
end

function FriendsUI:EnsureLegacyFooter(frame)
	if not frame.AddFriendButton then
		frame.AddFriendButton = CreateFrame("Button", nil, frame, "BFLLegacyAddFriendButtonTemplate")
		frame.SendMessageButton = CreateFrame("Button", nil, frame, "BFLLegacySendMessageButtonTemplate")
		BFL:GetModule("FriendsList"):UpdateSendMessageButton()
	end
end

function FriendsUI:EnsureRecruitmentButton(frame)
	if frame and not frame.RecruitmentButton then
		local button = CreateFrame("Button", nil, frame, "BFLLegacyRecruitmentButtonTemplate")
		button:SetText(GetL().RAF_RECRUITMENT)
		frame.RecruitmentButton = button
	end
end

function FriendsUI:CaptureLegacyLayout()
	if self.legacyState or not BetterFriendsFrame then
		return
	end
	local frame = BetterFriendsFrame
	local fields = {
		"RecentAlliesFrame",
		"RecruitAFriendFrame",
		"QuickJoinFrame",
		"RaidFrame",
		"GuildFrame",
		"IgnoreListWindow",
	}
	local state = { frames = {}, regions = {} }
	for _, field in ipairs(fields) do
		state.frames[field] = CaptureFrameState(frame[field])
	end
	local nestedFrames = {
		["recentAllies.scrollBox"] = frame.RecentAlliesFrame and frame.RecentAlliesFrame.ScrollBox,
		["recentAllies.scrollBar"] = frame.RecentAlliesFrame and frame.RecentAlliesFrame.ScrollBar,
		["recruitAFriend.scrollBox"] = frame.RecruitAFriendFrame and frame.RecruitAFriendFrame.RecruitList and frame.RecruitAFriendFrame.RecruitList.ScrollBox,
		["recruitAFriend.scrollBar"] = frame.RecruitAFriendFrame and frame.RecruitAFriendFrame.RecruitList and frame.RecruitAFriendFrame.RecruitList.ScrollBar,
		["quickJoin.scrollBar"] = frame.QuickJoinFrame and frame.QuickJoinFrame.ContentInset and frame.QuickJoinFrame.ContentInset.ScrollBar,
		["guild.scrollBox"] = frame.GuildFrame and frame.GuildFrame.ScrollBox,
		["guild.scrollBar"] = frame.GuildFrame and frame.GuildFrame.ScrollBar,
		["guild.searchBox"] = frame.GuildFrame and frame.GuildFrame.SearchBox,
		["guild.filterDropdown"] = frame.GuildFrame and frame.GuildFrame.FilterDropdown,
		["guild.sortDropdown"] = frame.GuildFrame and frame.GuildFrame.SortDropdown,
		["guild.actionsButton"] = frame.GuildFrame and frame.GuildFrame.ActionsButton,
		["guild.listInset"] = frame.GuildFrame and frame.GuildFrame.ListInset,
	}
	for key, nestedFrame in pairs(nestedFrames) do
		state.frames[key] = CaptureFrameState(nestedFrame)
	end
	local header = frame.FriendsTabHeader
	local account = header and header.BattlenetFrame
	state.frames["bnet.BroadcastFrame"] = CaptureFrameState(account and account.BroadcastFrame)
	local regionMap = {
		["guild.searchIcon"] = frame.GuildFrame and frame.GuildFrame.SearchBox and frame.GuildFrame.SearchBox.searchIcon,
		["guild.searchInstructions"] = frame.GuildFrame and frame.GuildFrame.SearchBox and frame.GuildFrame.SearchBox.Instructions,
		["guild.searchBackdrop"] = frame.GuildFrame and frame.GuildFrame.SearchBox and frame.GuildFrame.SearchBox.Backdrop,
	}
	for key, region in pairs(regionMap) do
		state.regions[key] = CaptureRegionState(region)
	end
	CaptureLegacyWhoLayout(state, frame.WhoFrame)
	self.legacyState = state
end

function FriendsUI:OnBroadcastFrameCreated(frame)
	if self.legacyState then
		self.legacyState.frames["bnet.BroadcastFrame"] = CaptureFrameState(frame)
	end
	self:InstallBroadcastFrameAnchorHook()
end

function FriendsUI:OnDeferredViewCreated(key, view)
	if key == "RecruitAFriendFrame" then
		self:EnsureRecruitmentButton(BetterFriendsFrame)
	end
	local state = self.legacyState
	if state then
		state.frames[key] = CaptureFrameState(view)
		if key == "RecruitAFriendFrame" and view.RecruitList then
			state.frames["recruitAFriend.scrollBox"] = CaptureFrameState(view.RecruitList.ScrollBox)
			state.frames["recruitAFriend.scrollBar"] = CaptureFrameState(view.RecruitList.ScrollBar)
		elseif key == "QuickJoinFrame" then
			state.frames["quickJoin.scrollBar"] = CaptureFrameState(view.ContentInset and view.ContentInset.ScrollBar)
		elseif key == "GuildFrame" then
			for saved, field in pairs({
				scrollBox = "ScrollBox", scrollBar = "ScrollBar", searchBox = "SearchBox", filterDropdown = "FilterDropdown",
				sortDropdown = "SortDropdown", actionsButton = "ActionsButton", listInset = "ListInset",
			}) do
				state.frames["guild." .. saved] = CaptureFrameState(view[field])
			end
			local search = view.SearchBox
			state.regions["guild.searchIcon"] = CaptureRegionState(search and search.searchIcon)
			state.regions["guild.searchInstructions"] = CaptureRegionState(search and search.Instructions)
			state.regions["guild.searchBackdrop"] = CaptureRegionState(search and search.Backdrop)
		end
	end
	if key == "RaidFrame" and self:IsModernActive() then
		self:ApplyModernActionButtonTemplates()
	end
end

local function ApplyModernWhoActionButtonTemplates(who)
	if who then
		EnsureModernActionButton(who, "WhoButton")
		EnsureModernActionButton(who, "AddFriendButton")
		EnsureModernActionButton(who, "GroupInviteButton")
	end
end

function FriendsUI:OnWhoFrameCreated(who)
	if self.legacyState then
		CaptureLegacyWhoLayout(self.legacyState, who)
	elseif self:IsModernActive() then
		self:CaptureLegacyLayout()
	end
	if self:IsModernActive() then
		ApplyModernWhoActionButtonTemplates(who)
	end
end

function FriendsUI:ApplyModernActionButtonTemplates()
	local frame = BetterFriendsFrame
	if not frame then
		return
	end
	ApplyModernWhoActionButtonTemplates(frame.WhoFrame)
	local raid = frame.RaidFrame
	local control = raid and raid.ControlPanel
	if control then
		local raidInfo = EnsureModernActionButton(control, "RaidInfoButton")
		ConfigureModernRaidInfoButton(raidInfo, control.BFL_LegacyRaidInfoButton)
		local readyCheck = EnsureModernActionButton(control, "ReadyCheckButton", "SquareIconButtonTemplate")
		ConfigureModernReadyCheckButton(readyCheck, control.BFL_LegacyReadyCheckButton)
	end
	if raid then
		EnsureModernActionButton(raid, "RaidToolsButton")
		EnsureModernActionButton(raid, "ConvertToRaidButton")
	end
end

function FriendsUI:RestoreLegacyActionButtonTemplates()
	local frame = BetterFriendsFrame
	if not frame then
		return
	end
	local who = frame.WhoFrame
	if who then
		RestoreLegacyActionButton(who, "WhoButton")
		RestoreLegacyActionButton(who, "AddFriendButton")
		RestoreLegacyActionButton(who, "GroupInviteButton")
	end
	local raid = frame.RaidFrame
	local control = raid and raid.ControlPanel
	if control then
		RestoreLegacyActionButton(control, "RaidInfoButton")
		RestoreLegacyActionButton(control, "ReadyCheckButton")
	end
	if raid then
		RestoreLegacyActionButton(raid, "RaidToolsButton")
		RestoreLegacyActionButton(raid, "ConvertToRaidButton")
	end
end

local function CreateNativeBattleTagCopyButton(bar)
	if not (BFL.IsMainline and C_XMLUtil and C_XMLUtil.GetTemplateInfo) then
		return
	end

	local template = "SocialUICopyBattleTagToClipboardButtonTemplate"
	if not C_XMLUtil.GetTemplateInfo(template) and C_AddOns and C_AddOns.LoadAddOn then
		pcall(C_AddOns.LoadAddOn, "Blizzard_SocialUI")
	end
	if not C_XMLUtil.GetTemplateInfo(template) then
		return
	end

	local button = CreateFrame("Button", nil, bar, template)
	button:Hide()
	if not button:GetScript("OnClick") then
		return
	end

	-- Let the hardware click reach the inherited Blizzard script directly.
	button:SetAllPoints(bar.CopyBattleTagButton)
	return button
end

function FriendsUI:CreateModernRoot()
	if self.root or not BetterFriendsFrame or not BFL.IsRetail then
		return self.root
	end
	local root = CreateFrame("Frame", nil, BetterFriendsFrame, "BFLModernFriendsRootTemplate")
	root:SetAllPoints(BetterFriendsFrame)
	root:SetFrameLevel(BetterFriendsFrame:GetFrameLevel() + 1)
	root.PortraitOverlay = BetterFriendsFrame.WindowPortrait
	root:Hide()
	self.root = root

	if root.FilterBar.SortButton.SetupMenu then
		if BFL.PrepareOwnedMenuDropdown then BFL.PrepareOwnedMenuDropdown(root.FilterBar.SortButton) end
		root.FilterBar.SortButton:SetupMenu(function(_, rootDescription)
			self:PopulateSortMenu(rootDescription)
			BFL.SkinOwnedMenu(rootDescription)
		end)
	else
		root.FilterBar.SortButton:SetScript("OnClick", function(button)
			self:OpenSortMenu(button)
		end)
	end
	root.FilterBar.SortButton:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
		GameTooltip:SetText(GetL().FRIENDS_UI_SORT_TOOLTIP or "Sorting")
		GameTooltip:Show()
	end)
	root.FilterBar.SortButton:SetScript("OnLeave", GameTooltip_Hide)
	self:RefreshSortButtonText()

	local filterDropdown = root.FilterBar.FilterDropdown
	self:ReleaseHeaderMenuWhenHidden(filterDropdown)
	self:ReleaseHeaderMenuWhenHidden(root.FilterBar.SortButton)
	local QuickFilters = BFL:GetModule("QuickFilters")
	if filterDropdown and QuickFilters and QuickFilters.InitDropdown then
		QuickFilters:InitDropdown(filterDropdown)
		filterDropdown._bflModernInitialized = true
	end
	local menuButton = root.BattleNetBar.MenuButton
	menuButton:SetScript("OnClick", function(button)
		BetterFriendsFrame_ShowContactsMenu(button)
	end)
	menuButton:SetScript("OnEnter", function(button)
		BFL_Tooltip:SetOwner(button, "ANCHOR_RIGHT")
		GameTooltip_SetTitle(BFL_Tooltip, CONTACTS_MENU_NAME or "Menu")
		BFL_Tooltip:Show()
	end)
	menuButton:SetScript("OnLeave", BFL_Tooltip_Hide)
	menuButton:SetScript("OnMouseDown", function(button)
		if button.Icon and button.Icon.AdjustPointsOffset then
			button.Icon:AdjustPointsOffset(1, -1)
		end
	end)
	menuButton:SetScript("OnMouseUp", function(button)
		if button.Icon and button.Icon.AdjustPointsOffset then
			button.Icon:AdjustPointsOffset(-1, 1)
		end
	end)

	local addFriendButton = root.BottomActionBar.AddFriendButton
	addFriendButton:SetText(ADD_NEW_FRIEND or ADD_FRIEND or "Add Friend")
	addFriendButton:SetScript("OnClick", function()
		self:PerformContactAction()
	end)
	addFriendButton:HookScript("OnEnter", function(button)
		local chrome = self:GetContactChrome(self.selectedSection or "friends")
		if not button:IsEnabled() and chrome.action == "add_friend" then
			GameTooltip:SetOwner(button, "ANCHOR_TOPRIGHT", 6, 0)
			GameTooltip_AddErrorLine(GameTooltip, ADDING_FRIENDS_DISABLED or "Adding friends is currently disabled.")
			GameTooltip:Show()
		elseif not button:IsEnabled() and chrome.action == "quick_join" and button.tooltip then
			GameTooltip:SetOwner(button, "ANCHOR_TOPRIGHT", 6, 0)
			GameTooltip_AddErrorLine(GameTooltip, button.tooltip)
			GameTooltip:Show()
		end
	end)
	addFriendButton:HookScript("OnLeave", GameTooltip_Hide)

	local copyBattleTagButton = root.BattleNetBar.CopyBattleTagButton
	copyBattleTagButton:SetScript("OnClick", function()
		self:CopyBattleTag()
	end)
	copyBattleTagButton:SetScript("OnMouseDown", function(button)
		if button.Icon and button.Icon.AdjustPointsOffset then
			button.Icon:AdjustPointsOffset(1, -1)
		end
		if button.HighlightTexture and button.HighlightTexture.AdjustPointsOffset then
			button.HighlightTexture:AdjustPointsOffset(1, -1)
		end
	end)
	copyBattleTagButton:SetScript("OnMouseUp", function(button)
		if button.Icon and button.Icon.AdjustPointsOffset then
			button.Icon:AdjustPointsOffset(-1, 1)
		end
		if button.HighlightTexture and button.HighlightTexture.AdjustPointsOffset then
			button.HighlightTexture:AdjustPointsOffset(-1, 1)
		end
	end)
	copyBattleTagButton:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
		GameTooltip:SetText(GetL().FRIENDS_UI_COPY_BATTLETAG or "Copy BattleTag")
		GameTooltip:Show()
	end)
	copyBattleTagButton:SetScript("OnLeave", GameTooltip_Hide)
	root.BattleNetBar.NativeCopyBattleTagButton = CreateNativeBattleTagCopyButton(root.BattleNetBar)

	return root
end

function FriendsUI:LayoutBattleTagText(frame, bnetFrame)
	local left, right, copy = 4, 4, 0
	local bar = self.root and self.root.BattleNetBar
	if self:IsModernActive() and bar and bnetFrame:GetParent() == bar then
		left, right = 7, 7
		local status = frame.FriendsTabHeader.StatusDropdown
		if status and status:IsShown() then
			left = math.max(left, GetStatusDropdownInset() - GetPortraitHeaderInset() + status:GetWidth() + 4)
		end
		local streamerButton = frame.StreamerModeButton
		if streamerButton and streamerButton:IsShown() then right = streamerButton:GetWidth() + 14 end
		local button, native = bar.CopyBattleTagButton, bar.NativeCopyBattleTagButton
		if button:IsShown() or (native and native:IsShown()) then copy = button:GetWidth() + 8 end
	end

	BFL.FrameInitializer:LayoutBattleTagText(bnetFrame, left, right, copy)
end

function FriendsUI:LayoutBattleTagActions(bar, header, streamerButton)
	local frame = BetterFriendsFrame
	if not bar then
		bar = self.root and self.root.BattleNetBar
		header = frame and frame.FriendsTabHeader
		streamerButton = frame and frame.StreamerModeButton
	end
	local bnetFrame = header and header.BattlenetFrame
	local tag = bnetFrame and bnetFrame.Tag
	if not (bar and tag) then return end

	local offsetY = self:GetModernHeaderControlOffsetY()
	local _, themed = self:GetModernThemeColors()
	local menu = bar.MenuButton
	local menuSize = themed and MODERN_THEMED_MENU_BUTTON_SIZE or 34
	menu:SetSize(menuSize, menuSize)
	menu:ClearAllPoints()
	menu:SetPoint("RIGHT", bar, "RIGHT", -8, offsetY)
	local styleSwitch = self:UpdateStyleSwitchButton(bar)

	bnetFrame:ClearAllPoints()
	bnetFrame:SetPoint("LEFT", bar, "LEFT", GetPortraitHeaderInset(), offsetY)
	bnetFrame:SetPoint("RIGHT", styleSwitch or menu, "LEFT", -7, offsetY)
	local status = header.StatusDropdown
	if status then
		status:ClearAllPoints()
		status:SetPoint("LEFT", bar, "LEFT", GetStatusDropdownInset(), offsetY)
		status:SetSize(54, MODERN_TOP_CONTROL_HEIGHT)
		status:SetFrameLevel(bnetFrame:GetFrameLevel() + 1)
		self:ConstrainModernDropdownText(status, nil, 4)
	end

	local copyButton = bar.CopyBattleTagButton
	copyButton:ClearAllPoints()
	copyButton:SetPoint("LEFT", tag, "RIGHT", 8, 0)
	copyButton:SetFrameLevel(bar:GetFrameLevel() + 4)
	if bar.NativeCopyBattleTagButton then
		bar.NativeCopyBattleTagButton:SetFrameLevel(copyButton:GetFrameLevel())
	end

	if streamerButton then
		streamerButton:SetParent(bar)
		streamerButton:ClearAllPoints()
		streamerButton:SetPoint("RIGHT", bnetFrame, "RIGHT", -7, 0)
		streamerButton:SetSize(20, 20)
		streamerButton:SetFrameLevel(bar:GetFrameLevel() + 4)
	end
	if frame then self:LayoutBattleTagText(frame, bnetFrame) end
end

function FriendsUI:LayoutModernContactSearch(searchBox, filterBar, rightControl, fullWidth)
	searchBox:SetParent(filterBar)
	searchBox:ClearAllPoints()
	searchBox:SetPoint("LEFT", filterBar, "LEFT", 15, 0)
	if fullWidth then
		searchBox:SetPoint("RIGHT", filterBar, "RIGHT", -7, 0)
	else
		searchBox:SetPoint("RIGHT", rightControl, "LEFT", -7, 0)
	end
	searchBox:SetHeight(MODERN_TOP_CONTROL_HEIGHT)
	ApplyModernSearchBoxVisual(searchBox)
	if searchBox.Instructions then
		searchBox.Instructions:SetText(SOCIAL_UI_SEARCH_BOX_INSTRUCTIONS or SEARCH or "Search")
	end
end

function FriendsUI:ShouldReserveModernActionFooter(sectionID, chrome)
	chrome = chrome or self:GetContactChrome(sectionID)
	-- RAF keeps Blizzard's dedicated Recruitment button instead of using the
	-- shared BottomActionBar button. Its list still needs the same 60 px footer
	-- reservation or the final recruit card is laid out behind that button.
	return chrome.action ~= nil or sectionID == "recruit_a_friend"
end

function FriendsUI:ApplyContactChrome(sectionID, header)
	if BFL.NativeFriendsSearch then BFL.NativeFriendsSearch:QueueLayout() end
	if not self.root then
		return self:GetContactChrome(sectionID)
	end
	local root = self.root
	local chrome = self:GetContactChrome(sectionID)
	local simpleModeContacts = self:IsSimpleModeContactSection(sectionID)
	local showFilterBar = chrome.filterBar == true and not self:DoesSimpleModeHideFilterBar(sectionID)
	local showFilterControls = showFilterBar and not simpleModeContacts
	-- RAF owns a dedicated SocialUIActionButtonTemplate proxy. Keep the shared
	-- footer surface visible for that proxy without exposing the shared action.
	local showActionBar = self:ShouldReserveModernActionFooter(sectionID, chrome)
	local showSharedSearch = sectionID == "friends" or sectionID == "recent_allies" or chrome.searchOnly

	root.FilterBar:SetShown(showFilterBar)
	SafeShow(header and header.SearchBox, showFilterBar and showSharedSearch)
	self:HideModernLegacyHeaderDropdowns(header)
	SafeShow(root.FilterBar.FilterDropdown, showFilterControls and chrome.friendsFilter == true)
	SafeShow(root.FilterBar.RecentFilterDropdown, showFilterControls and chrome.recentFilter == true)
	SafeShow(root.FilterBar.SortButton, showFilterControls and chrome.sort == true)

	root.TopDivider:ClearAllPoints()
	if showFilterBar then
		root.TopDivider:SetPoint("TOPLEFT", root.FilterBar, "BOTTOMLEFT", 5, -3)
		root.TopDivider:SetPoint("TOPRIGHT", root.FilterBar, "BOTTOMRIGHT", -5, -3)
	else
		root.TopDivider:SetPoint("TOPLEFT", root.BattleNetBar, "BOTTOMLEFT", 5, -9)
		root.TopDivider:SetPoint("TOPRIGHT", root.BattleNetBar, "BOTTOMRIGHT", -5, -9)
	end

	root.BottomActionBar:SetShown(showActionBar)
	root.BottomDivider:SetShown(showActionBar)
		local actionButton = root.BottomActionBar.AddFriendButton
		if actionButton then
			actionButton:SetShown(chrome.action ~= nil and chrome.action ~= "who_actions")
			if chrome.action == "quick_join" then
				actionButton:SetText(JOIN_QUEUE or "Join Queue")
				local QuickJoin = BFL:GetModule("QuickJoin")
				if QuickJoin and QuickJoin.UpdateJoinButtonState then
					QuickJoin:UpdateJoinButtonState()
				else
					actionButton:SetEnabled(false)
				end
				if AreFriendsDisabled() then
					actionButton:SetEnabled(false)
				end
		elseif chrome.action == "add_friend" then
			local label = sectionID == "recent_allies" and SOCIAL_UI_RECENT_ALLIES_ADD_FRIEND_BUTTON_LABEL
				or sectionID == "friend_requests" and SOCIAL_UI_FRIEND_REQUESTS_ADD_FRIEND_BUTTON_LABEL
				or SOCIAL_UI_FRIENDS_LIST_ADD_FRIEND_BUTTON_LABEL
			actionButton:SetText(label or ADD_NEW_FRIEND or ADD_FRIEND or "Add Friend")
			actionButton:SetEnabled(not AreFriendsDisabled())
		elseif chrome.action == "guild_actions" then
			actionButton:SetText(GetL().GUILD_ACTIONS_MENU or "Guild Actions")
			local GuildFrame = BFL:GetModule("GuildFrame")
			actionButton:SetEnabled(not GuildFrame or not GuildFrame.IsInGuild or GuildFrame:IsInGuild())
		end
	end
	return chrome, showFilterBar
end

function FriendsUI:ApplyModernSectionTopChrome(sectionID)
	if not self.root then
		return
	end
	-- Flat themes already own their surface. Only Blizzard uses the native
	-- warm transition; section changes must not reveal it again.
	local _, themed = self:GetModernThemeColors()
	SafeShow(self.root.TopFade, not themed and not self:IsTableActive())
	SafeShow(self.root.TopDivider, sectionID ~= "raid")
end

function FriendsUI:RestoreLegacyHeaderActions()
	if not BetterFriendsFrame or self.appliedStyle ~= STYLE_LEGACY then
		return
	end
	local streamerButton = BetterFriendsFrame.StreamerModeButton
	local helpButton = BetterFriendsFrame.HelpButton
	if streamerButton then
		-- Modern temporarily reparents the XML button into its Battle.net bar.
		-- Rebuild the stable XML contract explicitly so later theme/layout passes
		-- cannot leave the shared button attached to Modern's hidden hierarchy.
		streamerButton:SetParent(BetterFriendsFrame)
		streamerButton:ClearAllPoints()
		streamerButton:SetPoint("RIGHT", BetterFriendsFrame.WindowLockButton or BetterFriendsFrame.CloseButton, "LEFT", -1, 0)
		streamerButton:SetSize(24, 24)
		streamerButton:SetFrameStrata("HIGH")
		streamerButton:SetFrameLevel(10)
		streamerButton:SetAlpha(1)
	end
	if helpButton then
		-- Modern places Raid Roster Help inside the raid control row. Legacy owns
		-- the same XML button in the title bar and must restore that hierarchy
		-- explicitly after every live style switch.
		helpButton:SetParent(BetterFriendsFrame)
		helpButton:SetSize(24, 24)
		helpButton:SetFrameStrata("HIGH")
		helpButton:SetFrameLevel(10)
		helpButton:SetAlpha(1)
		if helpButton.Icon then
			helpButton.Icon:SetSize(18, 18)
			helpButton.Icon:SetAlpha(1)
		end
	end

	local StreamerMode = BFL:GetModule("StreamerMode")
	if StreamerMode then
		StreamerMode.toggleButton = streamerButton or StreamerMode.toggleButton
		if StreamerMode.UpdateState then
			StreamerMode:UpdateState()
		elseif StreamerMode.UpdateAdjacentButtonAnchors then
			StreamerMode:UpdateAdjacentButtonAnchors()
		end
	end
	local db = GetDB()
	if streamerButton then
		streamerButton:SetShown(not db or db.showStreamerModeButton ~= false)
	end
	if helpButton then
		helpButton:SetShown(self:GetSelectedSection() == "raid")
	end
end

function FriendsUI:QueueLegacyHeaderActionRestore()
	if not (BetterFriendsFrame and BetterFriendsFrame:IsShown() and C_Timer and C_Timer.After) then
		return
	end

	-- Theme integrations and Settings Center can finish their live-switch work
	-- on the next frame. Two bounded callbacks keep Legacy authoritative without
	-- adding an OnUpdate or any work while the Friendlist is closed.
	self.legacyHeaderActionRestoreGeneration = (self.legacyHeaderActionRestoreGeneration or 0) + 1
	local generation = self.legacyHeaderActionRestoreGeneration
	local function RestoreIfCurrent()
		if generation == self.legacyHeaderActionRestoreGeneration and self.appliedStyle == STYLE_LEGACY
			and BetterFriendsFrame and BetterFriendsFrame:IsShown() then
			self:RestoreLegacyHeaderActions()
			return true
		end
	end
	C_Timer.After(0, function()
		if RestoreIfCurrent() then C_Timer.After(0.05, RestoreIfCurrent) end
	end)
end

function FriendsUI:AnchorModernScrollBar(scrollBar, scrollBox)
	if not (scrollBar and scrollBox) then
		return
	end
	local gap = self:GetModernScrollBarGap()
	scrollBar:ClearAllPoints()
	scrollBar:SetWidth(MODERN_SCROLL_BAR_WIDTH)
	scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", gap, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", gap, 0)
end

function FriendsUI:HideAllContentFrames()
	local frame = BetterFriendsFrame
	if not frame then
		return
	end
	for _, field in ipairs({ "ScrollFrame", "MinimalScrollBar", "RecentAlliesFrame", "RecruitAFriendFrame", "QuickJoinFrame", "WhoFrame", "RaidFrame", "GuildFrame", "SortFrame", "AddFriendButton", "SendMessageButton", "RecruitmentButton" }) do
		SafeShow(frame[field], false)
	end
end

function FriendsUI:HideLegacyTabs()
	local frame = BetterFriendsFrame
	if not frame then
		return
	end
	for _, field in ipairs({ "BottomTab1", "BottomTab2", "BottomTab3", "BottomTab4" }) do
		SafeShow(frame[field], false)
	end
	local header = frame.FriendsTabHeader
	if header then
		for _, field in ipairs({ "Tab1", "Tab2", "Tab3", "Tab4" }) do
			SafeShow(header[field], false)
		end
	end
end

function FriendsUI:RestoreLegacyMainInsetLayout()
	if self:IsModernActive() or not BetterFriendsFrame then
		return
	end
	local frame = BetterFriendsFrame
	local header = frame.FriendsTabHeader
	local firstTab = header and header.Tab1
	if not (frame.Inset and firstTab) then
		return
	end

	frame.Inset:SetAlpha(1)
	frame.Inset:ClearAllPoints()
	frame.Inset:SetPoint("TOPLEFT", firstTab, "BOTTOMLEFT", -4, 1)
	frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 26)

	if frame.ScrollFrame then
		frame.ScrollFrame:ClearAllPoints()
		frame.ScrollFrame:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 4, -4)
		frame.ScrollFrame:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", -22, 2)
		frame.ScrollFrame:SetFrameLevel(frame:GetFrameLevel() + 1)
		local scrollbar = frame.MinimalScrollBar
		if scrollbar then
			scrollbar:ClearAllPoints()
			scrollbar:SetPoint("TOPLEFT", frame.ScrollFrame, "TOPRIGHT", 5, 0)
			scrollbar:SetPoint("BOTTOMLEFT", frame.ScrollFrame, "BOTTOMRIGHT", 5, 0)
			scrollbar:SetFrameLevel(frame:GetFrameLevel() + 1)
		end
	end
end

function FriendsUI:LayoutModernContactBottomFade(root, frame)
	local background = frame and (frame.Bg or frame)
	local topFade = root and root.TopFade
	local bottomFade = root and root.BottomFade
	if not (background and topFade and bottomFade) then
		return false
	end

	-- The two SocialUI atlases intentionally have different native widths.  The
	-- visual edge of the bottom atlas must therefore take its width from the
	-- rendered top fade, rather than from its own atlas dimensions.
	local topWidth = topFade:GetWidth() or 0
	if topWidth <= 0 then
		return false
	end

	bottomFade:ClearAllPoints()
	bottomFade:SetPoint("BOTTOM", background, "BOTTOM")
	bottomFade:SetWidth(topWidth)
	return true
end

function FriendsUI:SynchronizeModernBottomFade()
	return BFL.IsRetail and self:LayoutModernContactBottomFade(self.root, BetterFriendsFrame) or false
end

function FriendsUI:QueueModernBottomFadeSync()
	local root = self.root
	if not (root and BetterFriendsFrame and BetterFriendsFrame:IsShown() and C_Timer and C_Timer.After)
		or root._bottomFadeSyncPending then
		return
	end
	root._bottomFadeSyncPending = true
	C_Timer.After(0, function()
		root._bottomFadeSyncPending = nil
		if self.root == root and BetterFriendsFrame and BetterFriendsFrame:IsShown() then
			self:SynchronizeModernBottomFade()
		end
	end)
end

function FriendsUI:LayoutModernContactTopSurface(surface, frame, bar, filterBar)
	surface.ContentBackground:ClearAllPoints()
	surface.ContentBackground:SetPoint("TOP", bar, "BOTTOM", 0, 5)
	surface.ContentBackground:SetPoint("LEFT", frame, "LEFT", 4, 0)
	surface.ContentBackground:SetPoint("RIGHT", frame, "RIGHT", -4, 0)
	surface.ContentBackground:SetPoint("BOTTOM", frame, "BOTTOM", 0, 4)

	surface.TopFade:ClearAllPoints()
	surface.TopFade:SetPoint("TOP", bar, "BOTTOM", 0, 5)

	filterBar:ClearAllPoints()
	filterBar:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 5)
	filterBar:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, 5)
end

function FriendsUI:ApplyModernRootGeometry()
	if not (self.root and BetterFriendsFrame) then
		return
	end
	local root = self.root
	local frame = BetterFriendsFrame
	local background = frame.Bg or frame
	local _, themed = self:GetModernThemeColors()
	local headerControlOffsetY = self:GetModernHeaderControlOffsetY()

	root.BattleNetBar:ClearAllPoints()
	root.BattleNetBar:SetPoint("TOPLEFT", background, "TOPLEFT", -3, -1)
	root.BattleNetBar:SetPoint("TOPRIGHT", background, "TOPRIGHT", 3, -1)
	local menuButtonSize = themed and MODERN_THEMED_MENU_BUTTON_SIZE or 34
	root.BattleNetBar.MenuButton:SetSize(menuButtonSize, menuButtonSize)
	root.BattleNetBar.MenuButton:ClearAllPoints()
	root.BattleNetBar.MenuButton:SetPoint("RIGHT", root.BattleNetBar, "RIGHT", -8, headerControlOffsetY)

	self:LayoutModernContactTopSurface(root, frame, root.BattleNetBar, root.FilterBar)
	root.FadeMask:ClearAllPoints()
	-- Both native fades use this exact mask. This is the actual region clipping
	-- mechanism; SetClipsChildren does not clip textures in a frame's own layer.
	root.FadeMask:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, 0)
	root.FadeMask:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)

	-- Keep Blizzard's native top fade centered. Bottom follows its rendered
	-- width, shares its mask, and uses Blizzard's Bg-relative anchor.
	self:SynchronizeModernBottomFade()
	-- Anchors resolve after the current layout pass. Repeat once so a newly
	-- created root never retains the bottom atlas' wider native width.
	self:QueueModernBottomFadeSync()

	root.FilterBar.SortButton:ClearAllPoints()
	root.FilterBar.SortButton:SetPoint("RIGHT", root.FilterBar, "RIGHT", -7, 0)
	root.FilterBar.SortButton:SetSize(92, MODERN_TOP_CONTROL_HEIGHT)
	root.FilterBar.FilterDropdown:ClearAllPoints()
	root.FilterBar.FilterDropdown:SetPoint("RIGHT", root.FilterBar.SortButton, "LEFT", -7, 0)
	root.FilterBar.FilterDropdown:SetSize(92, MODERN_TOP_CONTROL_HEIGHT)
	-- The dropdown arrow is baked into the native background atlas, so the
	-- one-pixel shorter control reduces it together with the text and icon.
	self:ConstrainModernDropdownText(root.FilterBar.FilterDropdown, 1)
	local recentFilter = root.FilterBar.RecentFilterDropdown
	if recentFilter then
		recentFilter:ClearAllPoints()
		recentFilter:SetPoint("RIGHT", root.FilterBar, "RIGHT", -7, 0)
		recentFilter:SetSize(92, MODERN_TOP_CONTROL_HEIGHT)
		self:ConstrainModernDropdownText(recentFilter, 1)
	end
	self:RefreshSortButtonText()

	root.BottomActionBar:ClearAllPoints()
	root.BottomActionBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
	root.BottomActionBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	root.TopDivider:ClearAllPoints()
	root.TopDivider:SetSize(400, 3)
	root.TopDivider:SetPoint("TOPLEFT", root.FilterBar, "BOTTOMLEFT", 5, -3)
	root.TopDivider:SetPoint("TOPRIGHT", root.FilterBar, "BOTTOMRIGHT", -5, -3)
	root.BottomDivider:ClearAllPoints()
	root.BottomDivider:SetHeight(3)
	root.BottomDivider:SetPoint("BOTTOMLEFT", root.BottomActionBar, "TOPLEFT", 5, -6)
	root.BottomDivider:SetPoint("BOTTOMRIGHT", root.BottomActionBar, "TOPRIGHT", -5, -6)

	local requests = root.RequestsFrame
	if requests then
		requests:ClearAllPoints()
		requests:SetPoint("TOPLEFT", root.BattleNetBar, "BOTTOMLEFT", 8, -3)
		requests:SetPoint("BOTTOMRIGHT", background, "BOTTOMRIGHT", -8, 8)
	end
end

local viewControlTheme = {
	Atlas = ApplyModernAtlasColor,
	Font = ApplyThemedFontColor,
	Controls = function(palette, themed, ...)
		for index = 1, select("#", ...) do
			local control = select(index, ...)
			if control then ApplyModernControlTheme(control, palette, themed) end
		end
	end,
	Search = function(search, palette, themed)
		if not search then return end
		ApplyThemedFontColor(search, search.Instructions, palette.disabledText, themed)
		ApplyTextureColor(
			search.searchIcon,
			themed and OpaqueThemeColor(palette.accent) or MODERN_BLIZZARD_THEME_COLORS.control
		)
	end,
}

function FriendsUI:ApplyModernVisibleControlTheme(palette, themed)
	local frame = BetterFriendsFrame
	if not frame then return end
	if frame.RecruitmentButton then
		ApplyModernControlTheme(frame.RecruitmentButton, palette, themed)
	end
	if frame.RecruitAFriendFrame then
		local raf = BFL:GetModule("RAF")
		if raf and raf.ApplyWindowControlTheme then
			raf:ApplyWindowControlTheme(frame.RecruitAFriendFrame, viewControlTheme, palette, themed)
		end
	end
	if (frame.WhoFrame or frame.GuildFrame) and self.ApplyDirectoryControlTheme then
		self:ApplyDirectoryControlTheme(frame.WhoFrame, frame.GuildFrame, viewControlTheme, palette, themed)
	end
	if frame.RaidFrame and self.ApplyRaidControlTheme then
		self:ApplyRaidControlTheme(frame.RaidFrame, viewControlTheme, palette, themed)
	end
	if frame.QuickJoinFrame and self.ApplyQuickJoinControlTheme then
		self:ApplyQuickJoinControlTheme(frame.QuickJoinFrame, viewControlTheme, palette, themed)
	end
	local helpIcon = frame.HelpButton and frame.HelpButton.Icon
	if helpIcon then
		SetTextureDesaturated(helpIcon, themed)
		ApplyTextureColor(
			helpIcon,
			themed and OpaqueThemeColor(palette.accent) or MODERN_BLIZZARD_THEME_COLORS.control
		)
	end
end

local renderer = {}

function renderer.ApplyModernDirectoryGeometry(self, sectionID)
	if self.LayoutModernDirectoryTab then
		self:LayoutModernDirectoryTab(
			sectionID, SafeShow, ApplyModernSearchBoxVisual, MODERN_TOP_CONTROL_HEIGHT, MODERN_SCROLL_BOX_RIGHT_INSET
		)
	end
end

function renderer.ApplyModernRaidGeometry(self)
	if self.LayoutModernRaidTab then
		self:LayoutModernRaidTab(SafeShow, ApplyAtlasTexture, ConfigureModernRaidInfoButton)
	end
end

function renderer.ApplyModernScrollBarGeometry(self, sectionID)
	local frame = BetterFriendsFrame
	if not (self.root and frame) then
		return
	end

	local allSections = sectionID == nil
	if allSections or sectionID == "friends" then
		self:AnchorModernScrollBar(frame.MinimalScrollBar, frame.ScrollFrame)
		local tableView = BFL:GetModule("TableView")
		if tableView then
			tableView:RequestConfigure(frame.ScrollFrame, "friends", frame.ScrollFrame and frame.ScrollFrame.ScrollBox, frame.MinimalScrollBar)
		end
	end

	local recentAllies = frame.RecentAlliesFrame
	if (allSections or sectionID == "recent_allies") and recentAllies and recentAllies.ScrollBox then
		recentAllies.ScrollBox:ClearAllPoints()
		recentAllies.ScrollBox:SetPoint("TOPLEFT", recentAllies, "TOPLEFT", 4, -2)
		recentAllies.ScrollBox:SetPoint("BOTTOMRIGHT", recentAllies, "BOTTOMRIGHT", -MODERN_SCROLL_BOX_RIGHT_INSET, -2)
		self:AnchorModernScrollBar(recentAllies.ScrollBar, recentAllies.ScrollBox)
		local tableView = BFL:GetModule("TableView")
		if tableView then
			tableView:RequestConfigure(recentAllies, "recent_allies", recentAllies.ScrollBox, recentAllies.ScrollBar)
		end
	end

	local recruitList = frame.RecruitAFriendFrame and frame.RecruitAFriendFrame.RecruitList
	if (allSections or sectionID == "recruit_a_friend") and recruitList and recruitList.ScrollBox then
		recruitList.ScrollBox:ClearAllPoints()
		recruitList.ScrollBox:SetPoint("TOPLEFT", recruitList.Header, "BOTTOMLEFT", 0, -3)
		recruitList.ScrollBox:SetPoint("BOTTOMRIGHT", recruitList, "BOTTOMRIGHT", -MODERN_SCROLL_BOX_RIGHT_INSET, 1)
		self:AnchorModernScrollBar(recruitList.ScrollBar, recruitList.ScrollBox)
	end

	local quickJoinInset = frame.QuickJoinFrame and frame.QuickJoinFrame.ContentInset
	if (allSections or sectionID == "quick_join") and quickJoinInset then
		self:AnchorModernScrollBar(quickJoinInset.ScrollBar, quickJoinInset.ScrollBoxContainer)
	end

	local who = frame.WhoFrame
	if (allSections or sectionID == "who") and who and who.ScrollBox then
		who.ScrollBox:ClearAllPoints()
		-- Header widths are calculated from this exact left edge. Keeping the
		-- ScrollBox flush with NameHeader makes every row column share the same
		-- horizontal origin instead of shifting all cells seven pixels right.
		who.ScrollBox:SetPoint("TOPLEFT", who.NameHeader, "BOTTOMLEFT", 0, -2)
		who.ScrollBox:SetPoint(
			"BOTTOMRIGHT",
			who.ListInset,
			"BOTTOMRIGHT",
			-MODERN_SCROLL_BOX_RIGHT_INSET,
			24
		)
		-- The scrollbar belongs below the Search Builder and above the totals.
		self:AnchorModernScrollBar(who.ScrollBar, who.ScrollBox)
	end

	local guild = frame.GuildFrame
	if (allSections or sectionID == "guild") and guild and guild.ScrollBox then
		local GuildFrame = BFL:GetModule("GuildFrame")
		if GuildFrame and GuildFrame.UpdateGuildListAnchors then
			-- Guild owns the vertical list start because its unified MOTD/News/Info
			-- area can sit above the roster. Do not overwrite that anchor here.
			GuildFrame:UpdateGuildListAnchors()
		else
			guild.ScrollBox:ClearAllPoints()
			guild.ScrollBox:SetPoint("TOPLEFT", guild.ListInset, "TOPLEFT", 4, -4)
			guild.ScrollBox:SetPoint("BOTTOMRIGHT", guild.ListInset, "BOTTOMRIGHT", -MODERN_SCROLL_BOX_RIGHT_INSET, 4)
			self:AnchorModernScrollBar(guild.ScrollBar, guild.ScrollBox)
		end
	end

	if self.requestsInitialized and (allSections or sectionID == "friend_requests") then
		self:LayoutRequestsFrame()
	end
end

function renderer.ApplyModernContentLayout(self, sectionID, skipNavigationRefresh)
	if not (self.root and BetterFriendsFrame) then
		return
	end
	local frame = BetterFriendsFrame
	local header = frame.FriendsTabHeader
	local headerControlOffsetY = self:GetModernHeaderControlOffsetY()
	local createdRecentFilter
	if sectionID == "recent_allies" then
		local filterBar = self.root.FilterBar
		local dropdown = filterBar.RecentFilterDropdown
		if not dropdown then
			dropdown = CreateFrame("DropdownButton", nil, filterBar, "BFLModernRecentFilterDropdownTemplate")
			filterBar.RecentFilterDropdown = dropdown
			createdRecentFilter = true
		end
		local recentAllies = BFL:GetModule("RecentAllies")
		if not dropdown._bflModernInitialized and recentAllies and recentAllies.InitializeFilterDropdown then
			dropdown._bflModernInitialized = recentAllies:InitializeFilterDropdown(dropdown)
		end
	end
	self:ApplyModernRootGeometry()
	self:HideLegacyTabs()
	if header then
		if header.StatusDropdown then
			header.StatusDropdown:SetParent(self.root.BattleNetBar)
			header.StatusDropdown:ClearAllPoints()
			header.StatusDropdown:SetPoint("LEFT", self.root.BattleNetBar, "LEFT", GetStatusDropdownInset(), headerControlOffsetY)
			header.StatusDropdown:SetSize(54, MODERN_TOP_CONTROL_HEIGHT)
			self:ConstrainModernDropdownText(header.StatusDropdown, nil, 4)
		end
		local bnetFrame = header.BattlenetFrame
		if bnetFrame then
			bnetFrame:SetParent(self.root.BattleNetBar)
			bnetFrame:ClearAllPoints()
			bnetFrame:SetPoint("LEFT", self.root.BattleNetBar, "LEFT", GetPortraitHeaderInset(), headerControlOffsetY)
			bnetFrame:SetPoint("RIGHT", self.root.BattleNetBar.MenuButton, "LEFT", -7, headerControlOffsetY)
			bnetFrame:Show()
			SafeShow(bnetFrame.Background, not (BFL.UsesFlatTheme and BFL:UsesFlatTheme()))
			SafeShow(bnetFrame.ContactsMenuButton, false)
			SafeShow(self.root.BattleNetBar.MenuButton, true)
			SafeShow(bnetFrame.SettingsButton, false)
		end
		if header.StatusDropdown and bnetFrame then
			header.StatusDropdown:SetFrameLevel(bnetFrame:GetFrameLevel() + 1)
		end
		self:LayoutBattleTagActions()
		self:HideModernLegacyHeaderDropdowns(header)
		local filterDropdown = self.root.FilterBar.FilterDropdown
		local QuickFilters = BFL:GetModule("QuickFilters")
		if filterDropdown and not filterDropdown._bflModernInitialized and QuickFilters and QuickFilters.InitDropdown then
			QuickFilters:InitDropdown(filterDropdown)
			filterDropdown._bflModernInitialized = true
		end
		local searchOnly = self:GetContactChrome(sectionID).searchOnly
		if header.SearchBox and (sectionID == "friends" or sectionID == "recent_allies" or searchOnly) then
			local fullWidth = searchOnly or self:ShouldShowSimpleModeSearch(sectionID)
			local searchRightControl = sectionID == "recent_allies" and self.root.FilterBar.RecentFilterDropdown or filterDropdown
			self:LayoutModernContactSearch(header.SearchBox, self.root.FilterBar, searchRightControl, fullWidth)
		end
	end
	local chrome, showFilter = self:ApplyContactChrome(sectionID, header)
	local reserveActionFooter = self:ShouldReserveModernActionFooter(sectionID, chrome)
	local raidLayout = sectionID == "raid"
	self:ApplyModernSectionTopChrome(sectionID)
	SafeShow(frame.AddFriendButton, false)
	SafeShow(frame.SendMessageButton, false)
	SafeShow(frame.RecruitmentButton, sectionID == "recruit_a_friend")

	if frame.Inset then
		frame.Inset:ClearAllPoints()
		if raidLayout then
			-- Match SocialUI's native raid content frame: it begins directly below
			-- the Battle.net bar and extends to the background's bottom edge.
			frame.Inset:SetPoint("TOPLEFT", self.root.BattleNetBar, "BOTTOMLEFT", 0, 5)
			frame.Inset:SetPoint("BOTTOMRIGHT", frame.Bg or frame, "BOTTOMRIGHT", 0, 0)
		elseif showFilter then
			frame.Inset:SetPoint("TOPLEFT", self.root.FilterBar, "BOTTOMLEFT", 8, -10)
			if reserveActionFooter then
				frame.Inset:SetPoint("BOTTOMRIGHT", self.root.BottomActionBar, "TOPRIGHT", -8, 1)
			else
				frame.Inset:SetPoint("BOTTOMRIGHT", frame.Bg or frame, "BOTTOMRIGHT", -8, 8)
			end
		else
			local background = frame.Bg or frame
			frame.Inset:SetPoint("TOPLEFT", self.root.TopDivider, "BOTTOMLEFT", 3, -7)
			if reserveActionFooter then
				frame.Inset:SetPoint("BOTTOMRIGHT", self.root.BottomActionBar, "TOPRIGHT", -8, 1)
			else
				frame.Inset:SetPoint("BOTTOMRIGHT", background, "BOTTOMRIGHT", -8, 8)
			end
		end
		frame.Inset:SetAlpha(0)
		frame.Inset:Show()
		local contentInsetTint = self.root.ContentInsetTint
		if contentInsetTint then
			contentInsetTint:ClearAllPoints()
			contentInsetTint:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT")
			if self.currentTheme == "msuf" and sectionID == "friends" then
				-- Carry the list surface behind the action button without extending the viewport.
				contentInsetTint:SetPoint("BOTTOMRIGHT", self.root.BottomActionBar, "BOTTOMRIGHT", -8, 5)
			else
				contentInsetTint:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT")
			end
		end
	end
	local definition = SECTION_BY_ID[sectionID]
	local child = definition and definition.contentFrame and frame[definition.contentFrame]
	if child then
		child:SetFrameLevel(self.root:GetFrameLevel() + 2)
		child:ClearAllPoints()
		child:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT")
		child:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT")
	end
	if sectionID == "friends" and frame.ScrollFrame then
		frame.ScrollFrame:ClearAllPoints()
		frame.ScrollFrame:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 4, -2)
		frame.ScrollFrame:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", -MODERN_SCROLL_BOX_RIGHT_INSET, -2)
		frame.ScrollFrame:SetFrameLevel(self.root:GetFrameLevel() + 2)
		if frame.MinimalScrollBar then
			frame.MinimalScrollBar:SetFrameLevel(self.root:GetFrameLevel() + 3)
		end
	end
	self:ApplyModernDirectoryGeometry(sectionID)
	if sectionID == "quick_join" and self.ApplyModernQuickJoinGeometry then
		self:ApplyModernQuickJoinGeometry(sectionID, MODERN_SCROLL_BOX_RIGHT_INSET)
	end
	local requests = self.root.RequestsFrame
	if requests then
		if sectionID == "friend_requests" then
			requests:ClearAllPoints()
			requests:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT")
			requests:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT")
		end
		requests:SetShown(sectionID == "friend_requests")
	end
	self:AnchorAuxiliaryWindow(frame.IgnoreListWindow, 0)
	if raidLayout then
		self:ApplyModernRaidGeometry()
		local RaidFrame = BFL:GetModule("RaidFrame")
		if RaidFrame and RaidFrame.UpdateGroupLayout then
			RaidFrame._lastLayoutWidth = nil
			RaidFrame._lastLayoutHeight = nil
			RaidFrame:UpdateGroupLayout()
		end
	end
	self:ApplyModernScrollBarGeometry(sectionID)
	self:ApplyFriendsRestrictionState(sectionID)
	if frame.TitleText then
		frame.TitleText:SetText(definition and (GetL()[definition.labelKey] or definition.id) or "BetterFriendlist")
	end
	if not skipNavigationRefresh then
		self:RefreshNavigation()
	end

	if createdRecentFilter and BFL:GetEffectiveTheme() ~= "blizzard" then
		local theme = BFL:GetModule("ThemeManager")
		if theme then theme:ApplyCurrentTheme("recent-allies-filter") end
	end

	-- Native tab setup can create controls or restore atlas artwork after the
	-- global theme pass.  Re-skin only the visible Modern content once its final
	-- geometry and visibility are known; this keeps Guild/Who/RAF correct on the
	-- first visit without touching the Legacy layout.
	if BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme() then
		local SkinEngine = BFL:GetModule("SkinEngine")
		local DarkTheme = BFL:GetModule("DarkTheme")
		if
			SkinEngine
			and SkinEngine.IsActive
			and SkinEngine:IsActive()
			and DarkTheme
			and DarkTheme.SkinModernVisibleMainContent
		then
			DarkTheme:SkinModernVisibleMainContent(SkinEngine, frame)
			self:RefreshModernSideTabSelection()
		end
	end
end

function renderer.ApplyModernLayout(self)
	local root = self:CreateModernRoot()
	if not root or not BetterFriendsFrame then
		return
	end
	self:CaptureLegacyLayout()
	self:ApplyModernActionButtonTemplates()
	root:Show()
	local frame = BetterFriendsFrame
	if frame.Inset.LegacyArt then frame.Inset.LegacyArt:Hide() end
	local portrait = root.PortraitOverlay
	frame.PortraitButton, frame.PortraitIcon, frame.PortraitMask = nil, nil, nil
	portrait:SetParent(root)
	portrait:SetFrameStrata(root:GetFrameStrata())
	portrait:SetFrameLevel(root:GetFrameLevel() + 20)
	local header = frame.FriendsTabHeader
	local headerControlOffsetY = self:GetModernHeaderControlOffsetY()
	if BFL.FrameInitializer and BFL.FrameInitializer.InitializeStatusDropdown then
		BFL.FrameInitializer:InitializeStatusDropdown(frame)
	end
	self:HideLegacyTabs()
	if header then
		for _, field in ipairs({ "Tab1", "Tab2", "Tab3", "Tab4", "PrimarySortDropdown", "SecondarySortDropdown", "SettingsButton" }) do
			SafeShow(header[field], false)
		end
		if header.StatusDropdown then
			header.StatusDropdown:SetParent(root.BattleNetBar)
			header.StatusDropdown:ClearAllPoints()
			header.StatusDropdown:SetPoint("LEFT", root.BattleNetBar, "LEFT", GetStatusDropdownInset(), headerControlOffsetY)
			header.StatusDropdown:SetSize(54, MODERN_TOP_CONTROL_HEIGHT)
			self:ConstrainModernDropdownText(header.StatusDropdown, nil, 4)
			header.StatusDropdown:Show()
		end
		if header.BattlenetFrame then
			local bnetFrame = header.BattlenetFrame
			bnetFrame:SetParent(root.BattleNetBar)
			bnetFrame:ClearAllPoints()
			bnetFrame:SetPoint("LEFT", root.BattleNetBar, "LEFT", GetPortraitHeaderInset(), headerControlOffsetY)
			bnetFrame:SetPoint("RIGHT", root.BattleNetBar.MenuButton, "LEFT", -7, headerControlOffsetY)
			bnetFrame:Show()
			SafeShow(bnetFrame.Background, not (BFL.UsesFlatTheme and BFL:UsesFlatTheme()))
			SafeShow(bnetFrame.ContactsMenuButton, false)
			SafeShow(root.BattleNetBar.MenuButton, true)
			SafeShow(bnetFrame.SettingsButton, false)
		end
		if header.StatusDropdown and header.BattlenetFrame then
			header.StatusDropdown:SetFrameLevel(header.BattlenetFrame:GetFrameLevel() + 1)
		end
		self:InstallBroadcastFrameAnchorHook()
		self:LayoutBattleTagActions()
		self:HideModernLegacyHeaderDropdowns(header)
		local filterDropdown = root.FilterBar.FilterDropdown
		local QuickFilters = BFL:GetModule("QuickFilters")
		if filterDropdown and not filterDropdown._bflModernInitialized and QuickFilters and QuickFilters.InitDropdown then
			QuickFilters:InitDropdown(filterDropdown)
			filterDropdown._bflModernInitialized = true
		end
		if header.SearchBox then
			header.SearchBox:SetParent(root.FilterBar)
			header.SearchBox:ClearAllPoints()
			header.SearchBox:SetPoint("LEFT", root.FilterBar, "LEFT", 15, 0)
			header.SearchBox:SetPoint("RIGHT", filterDropdown, "LEFT", -7, 0)
			header.SearchBox:SetHeight(MODERN_TOP_CONTROL_HEIGHT)
			ApplyModernSearchBoxVisual(header.SearchBox)
			if header.SearchBox.Instructions then
				header.SearchBox.Instructions:SetText(SOCIAL_UI_SEARCH_BOX_INSTRUCTIONS or SEARCH or "Search")
			end
		end
	end
	self:ApplyModernPortrait()
	self:RefreshBattleTag()
end

local function RestoreLegacyHeaderGeometry(frame)
	local header = frame.FriendsTabHeader
	local title = frame.TitleContainer.TitleText
	title:ClearAllPoints()
	title:SetPoint("TOP", frame.TitleContainer, "TOP", 0, -5)
	title:SetPoint("LEFT", frame.TitleContainer)
	title:SetPoint("RIGHT", frame.TitleContainer)
	title:SetText("BetterFriendlist")

	local account = header.BattlenetFrame
	account:SetParent(header)
	account:SetFrameLevel(header:GetFrameLevel() + 1)
	account:ClearAllPoints()
	account:SetPoint("TOP", frame.TitleContainer, "TOP", 10, -26)
	account:SetSize(190, 29)
	SafeShow(account.Background, true)

	local status = header.StatusDropdown
	status:SetParent(header)
	status:SetFrameLevel(header:GetFrameLevel() + 1)
	status:ClearAllPoints()
	status:SetPoint("RIGHT", account, "LEFT", -7, 0)
	status:SetSize(51, 25)

	local search = header.SearchBox
	search:SetParent(header)
	search:SetFrameLevel(header:GetFrameLevel() + 2)
	search:ClearAllPoints()
	search:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 10, 60)
	search:SetSize(220, 28)
	search.BFL_LastWidth = nil
	if search.searchIcon then
		search.searchIcon:ClearAllPoints()
		search.searchIcon:SetPoint("LEFT", search, "LEFT", 1, -1)
	end
	if search.Instructions then
		search.Instructions:ClearAllPoints()
		search.Instructions:SetPoint("LEFT", search, "LEFT", 16, -1)
		search.Instructions:SetPoint("RIGHT", search, "RIGHT", -20, -1)
		search.Instructions:SetText(search.instructionText)
	end
end

function renderer.RestoreLegacyLayout(self)
	if not BetterFriendsFrame then
		return
	end
	SafeShow(self.root, false)
	self:EnsureLegacyHeaderControls(BetterFriendsFrame)
	self:EnsureLegacyFooter(BetterFriendsFrame)
	self:RestoreLegacyActionButtonTemplates()
	if self.RestoreLegacyQuickJoinGeometry then self:RestoreLegacyQuickJoinGeometry() end
	if self.legacyState then
		for _, state in pairs(self.legacyState.frames) do
			RestoreFrameState(state, true)
		end
		for _, state in pairs(self.legacyState.regions or {}) do
			RestoreRegionState(state)
		end
	end
	RestoreLegacyHeaderGeometry(BetterFriendsFrame)
	self:InstallBroadcastFrameAnchorHook()
	self:RefreshBattleTag()
	self:ApplyLegacyWindowChrome(BetterFriendsFrame)
	self:RestoreLegacyTabs(false)
	self:RestoreLegacyMainInsetLayout()
	local who = BetterFriendsFrame.WhoFrame
	if who then
		for _, headerButton in ipairs({ who.NameHeader, who.ColumnDropdown, who.LevelHeader, who.ClassHeader }) do
			if headerButton then
				for _, key in ipairs({ "Left", "Middle", "Right" }) do
					local texture = headerButton[key]
					if texture then
						texture:SetHeight(35)
						local left, right = key == "Left" and 0 or key == "Middle" and 0.078125 or 0.90625,
							key == "Left" and 0.078125 or key == "Middle" and 0.90625 or 1
						texture:SetTexCoord(left, right, 0, 1)
						texture:SetDesaturated(false)
						texture:SetVertexColor(1, 1, 1, 1)
						texture:Show()
					end
				end
				headerButton.BFL_ModernHeaderTone = nil
				SafeShow(headerButton.Background, true)
				SafeShow(headerButton.NineSlice, true)
				if headerButton.BFL_ModernHeaderBackground then
					headerButton.BFL_ModernHeaderBackground:SetDesaturated(false)
					headerButton.BFL_ModernHeaderBackground:SetVertexColor(1, 1, 1, 1)
					headerButton.BFL_ModernHeaderBackground:Hide()
				end
			end
		end
		SafeShow(who.ListInset and who.ListInset.Bg, true)
		SafeShow(who.ListInset and who.ListInset.NineSlice, true)
		SafeShow(who.EditBox and who.EditBox.Backdrop, true)
	end
	local guild = BetterFriendsFrame.GuildFrame
	if guild then
		SafeShow(guild.ListInset and guild.ListInset.Bg, true)
		SafeShow(guild.ListInset and guild.ListInset.NineSlice, true)
		SafeShow(guild.HeaderDivider, true)
		local GuildFrame = BFL:GetModule("GuildFrame")
		if GuildFrame and GuildFrame.UpdateLayout then
			GuildFrame._lastLayoutWidth = nil
			GuildFrame:UpdateLayout()
		end
		-- Guild's XML OnLoad can run while the saved style is Modern. Let the
		-- Guild module restore both the Legacy rail and its feature-bar offset.
		if GuildFrame and GuildFrame.UpdateGuildListAnchors then
			GuildFrame:UpdateGuildListAnchors()
		end
	end
	if self.RestoreLegacyRaidGeometry then self:RestoreLegacyRaidGeometry(SafeShow) end
	local RaidFrame = BFL:GetModule("RaidFrame")
	if BetterFriendsFrame.RaidFrame and RaidFrame and RaidFrame.UpdateControlPanel then
		RaidFrame._lastLayoutWidth = nil
		RaidFrame._lastLayoutHeight = nil
		RaidFrame._lastLayoutModern = nil
		RaidFrame:UpdateGroupLayout()
		RaidFrame:UpdateControlPanel()
	end
	if BFL.UpdatePortraitVisibility then
		BFL:UpdatePortraitVisibility()
	end
	if BFL.FrameInitializer and BFL.FrameInitializer.InitializeStatusDropdown then
		BFL.FrameInitializer:InitializeStatusDropdown(BetterFriendsFrame)
	end
	if BFL.FrameInitializer and BFL.FrameInitializer.InitializeSortDropdowns then
		BFL.FrameInitializer:InitializeSortDropdowns(BetterFriendsFrame)
	end
	local QuickFilters = BFL:GetModule("QuickFilters")
	local header = BetterFriendsFrame.FriendsTabHeader
	if QuickFilters and QuickFilters.InitDropdown and header and header.QuickFilterDropdown then
		QuickFilters:InitDropdown(header.QuickFilterDropdown)
	end
	local WhoFrame = BFL:GetModule("WhoFrame")
	if WhoFrame and WhoFrame.RestoreLegacySearchBuilderLayout then
		WhoFrame:RestoreLegacySearchBuilderLayout()
	end
	if WhoFrame and WhoFrame.UpdateResponsiveLayout then
		WhoFrame._lastLayoutWidth = nil
		WhoFrame:UpdateResponsiveLayout()
	end
end

FriendsUI.windowRenderer = renderer
