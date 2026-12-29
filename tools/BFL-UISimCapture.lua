-- The PowerShell runner supplies the fixture, width and optional hint or editor scene.
-- Load through wow-sim --exec-lua only. This file is excluded from the addon package.
assert(A_Admin and A_Admin.SetManualClock and A_Admin.AdvanceTime, "WoW UI Simulator is required")
assert(BFL:LoadOnDemandAddOn(BFL.DEVTOOLS_ADDON), "BetterFriendlist_DevTools could not be loaded")
local preview = assert(BFL:GetModule("PreviewMode"))
local settings = assert(BFL:GetModule("FrameSettings"))
local frame = assert(BetterFriendsFrame or BFL:EnsureFriendsWindow())
-- The Settings-only profiles reuse the standard friend data at both widths.
local lineSample = profile == "toast_lines"
local wrapSample = profile == "toast_wrap" or lineSample
local quickJoinSample = profile == "toast_quick_join" or wrapSample
if quickJoinSample then
	assert(feedbackScene == "notifications", "Use the notifications scene for toast_quick_join")
	profile = "friends_headers_i18n"
end
if feedbackScene == "notifications" then
	-- Exercise both states without touching Blizzard's Social button.
	BFL:GetModule("Notifications").quickJoin.Available = function() return quickJoinSample end
end
local smartScene = (profile == "smart_groups" or profile == "smart_group_manage" or profile == "smart_group_confirm") and profile
if smartScene then profile = "friends_headers_i18n" end
local quickFilterScene
if profile == "quickfilter_draft" or profile == "quickfilter_excluded" or profile == "quickfilter_advanced" then
	assert(feedbackScene == "filters", "Use a QuickFilter profile with settings_feedback and filters or filters-narrow")
	quickFilterScene, profile = profile, "friends_headers_i18n"
end
local profileID, profileDefinition = preview:GetProfileDefinition(profile)
assert(profileDefinition, "Unknown BFL preview profile: " .. profile)

-- The addon loads only the client's locale, so German scenes run the deDE file the runner embeds.
local function UseGermanLocale()
	BFL_LOCALE = {}
	BFL.ConfiguredLocale = "deDE"
	BFL.Locales = BFL.Locales or {}
	assert(loadstring(germanLocaleSource, "@Locales/deDE.lua"))("BetterFriendlist", BFL)
end

local function MarkCaptureComplete(owner)
	-- The screenshot command can exit zero after a Lua error.
	local marker = CreateFrame("Frame", "BFLUISimCaptureComplete", owner)
	marker:SetSize(1, 1)
	marker:SetPoint("TOPLEFT")
	marker:Hide()
end

A_Admin.SetManualClock(GetTime())
if showTableSettings then BetterFriendlistDB.appearanceOnboardingVersion = BFL.APPEARANCE_ONBOARDING_VERSION end
-- The kit predates the characterless-login capability queried by recent-ally search.
if C_GameRules and not C_GameRules.IsCharacterlessLoginActive then C_GameRules.IsCharacterlessLoginActive = function() return false end end
-- The prepared kit omits the trivial-level-range query used by native difficulty colors.
if not UnitQuestTrivialLevelRange then UnitQuestTrivialLevelRange = function() return 10 end end
if classicSettings then
	-- The Retail kit supplies the widgets. Reproduce Classic's missing
	-- Mainline FriendsUI module after opening the legacy friends window.
	if narrow then UseGermanLocale() end
	assert(BFL:GetModule("FriendsUI"):SetStyle("legacy"))
	if not frame:IsShown() then ToggleBetterFriendsFrame(1) end
	if BFLAppearanceOnboardingFrame then BFLAppearanceOnboardingFrame:Hide() end
	BFL.IsClassic, BFL.IsMainline = true, false
	BFL.Modules.FriendsUI, BFL.FriendsUI = nil, nil
	frame:SetScale(narrow and 1.17 or 1)
	frame:SetSize(380, 540)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", narrow and 4 or 42, narrow and -65 or -40)
	BFL:GetModule("Settings"):ShowLegacy()
	for _ = 1, 10 do A_Admin.AdvanceTime(0.016) end
	local panel = assert(BetterFriendlistSettingsFrame, "Classic Settings did not load")
	assert(panel:IsShown() and panel.BFL_DockSide, "Classic Settings did not dock")
	MarkCaptureComplete(UIParent)
	return
end
if showSelfAndColumnFonts and narrow then UseGermanLocale() end
if interfaceStyle then assert(BFL:GetModule("FriendsUI"):SetStyle(interfaceStyle), "Could not set interface style") end
if hintStyle then
	local friendsUI = assert(BFL:GetModule("FriendsUI"))
	assert(friendsUI:SetStyle(hintStyle) and friendsUI:GetAppliedStyle() == hintStyle,
		"Could not switch the simulator friends window to " .. hintStyle)
end
if profileDefinition.components and profileDefinition.components.recent_allies then
	-- Rendering fixture only: the kit does not enable the recent-ally backend.
	C_RecentAllies = C_RecentAllies or {}
	C_RecentAllies.IsSystemEnabled = function() return true end
	BFL.HasRecentAllies = true
	local recentAllies = BFL:GetModule("RecentAllies")
	if recentAllies.OnLoad and frame.RecentAlliesFrame then
		recentAllies:OnLoad(frame.RecentAlliesFrame)
	end
end
-- Explicitly provide the missing capabilities only for their isolated
-- preview profiles. Keep the real section selection and rendering paths.
if profileID == "quick_join" then
	C_SocialQueue = C_SocialQueue or {}
	C_SocialQueue.IsSystemSupported = function() return true end
	C_SocialQueue.IsSystemEnabled = function() return true end
	-- Refresh the availability cached during the simulator's login before
	-- the on-demand frame decides whether to initialize its ScrollBox.
	BFL:GetModule("QuickJoin"):Initialize()
elseif profileID == "guild" then
	BetterFriendlistDB.enableBetaFeatures = true
	BetterFriendlistDB.enableGuildTab = true
end
local layout = settings:GetLayoutKey()
local defaultWidth, height = settings:GetDefaultSize(layout)
-- Let the production size handler clamp the narrow variant to its supported minimum.
settings:ApplySize(narrow and 1 or defaultWidth, height)
-- The source TOC omits the QA-only slash command. DevTools is loaded explicitly
-- above, so run the same preview handler without changing the shipped TOC.
preview:HandleCommand(profile)
for _ = 1, 160 do
	if not preview.activationInProgress then
		break
	end
	A_Admin.AdvanceTime(0.016)
end
assert(preview.activeProfile == profileID and not preview.activationInProgress and not preview.activationTrace,
	"BFL preview did not finish: " .. profile)
assert(frame:IsVisible(), "BFL friends frame is hidden")
if profileID == "quick_join" then
	local quickJoin = BFL:GetModule("QuickJoin")
	assert(quickJoin._lastEntries and #quickJoin._lastEntries > 0
		and #quickJoin._lastEntries == #quickJoin.availableGroups, "Missing Quick Join preview cards")
end
local smartFilter, smartID = "custom_filter_7", "smart:custom_filter_7"
if smartScene and feedbackScene ~= "filters" then
	-- A saved, menu-hidden QuickFilter must work before the Settings addon loads.
	local db, registry = BFL:GetModule("DB"), BFL:GetModule("FilterSortRegistry")
	db:Set("enableBetaFeatures", true)
	local saved = registry:EnsureDB()
	saved.customQuickFilters[smartFilter] = {
		id = smartFilter, name = narrow and "Online und verfügbar" or "Online and available", smartGroup = true,
		icon = registry:GetQuickFilterIcon("online"),
		ast = { type = "group", op = "AND", children = {
			{ type = "condition", field = "online", op = "is", value = true },
			{ type = "condition", field = "afk", op = "is", value = false },
			{ type = "condition", field = "dnd", op = "is", value = false },
		} },
	}
	saved.quickFilterVisibility[smartFilter] = false
	saved.quickFilterOrder[#saved.quickFilterOrder + 1] = smartFilter
	db:Set("groupOrder", { "favorites", smartID, "nogroup" })
	registry:InvalidateCaches()
	local list = BFL:GetModule("FriendsList")
	list:RenderDisplay(true)
	for _ = 1, 12 do A_Admin.AdvanceTime(0.016) end
	assert(not registry:IsQuickFilterVisible(smartFilter), "Smart Group forced a visible menu filter")
	local matches = list:GetFriendsForGroup(smartID)
	assert(#matches > 0, "No friends in the smart group")
	for _, friend in ipairs(matches) do
		local game = friend.gameAccountInfo
		assert(not (game and (game.isAFK or game.isGameAFK or game.isDND or game.isGameBusy)),
			"Available friends include an away or busy login")
	end
	assert(not BFL:GetModule("Groups"):Get(smartID), "Smart Group entered manual group management")
end
assert(not narrow or frame:GetWidth() < defaultWidth, "Narrow capture did not shrink the frame")
if profileDefinition.section then
	assert(preview.activeSection == profileDefinition.section, "BFL preview did not open " .. profileDefinition.section)
end

frame:ClearAllPoints()
frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -32)
for _ = 1, 8 do
	A_Admin.AdvanceTime(0.016)
end

local function restoreCardAlignment(parent)
	if not parent:IsVisible() then
		return
	end
	-- These fields together identify the visible friend cards. Their star anchors stay as rendered.
	if parent.Name and parent.Info and parent.favoriteIcon then
		for _, key in ipairs(leftAlignedFields) do
			local text = parent[key]
			if text:GetJustifyH() == "CENTER" then
				text:SetJustifyH("LEFT")
			end
		end
	end
	for _, child in ipairs({ parent:GetChildren() }) do
		restoreCardAlignment(child)
	end
end

if (layout == "RetailModern" or layout == "RetailTable") and #leftAlignedFields > 0 then
	restoreCardAlignment(frame)
end

if showBorrowedSearchSkin then
	BFL:GetModule("ThemeManager"):SetTheme("blizzard", "borrowed-search-fixture")
	BFL.NativeFriendsSearch:ReleaseInput()
	local native = CreateFrame("Frame", nil, UIParent)
	native:Hide()
	local view = CreateFrame("Frame", nil, native)
	view:SetSize(400, 600)
	view:SetPoint("TOPLEFT", native, "TOPLEFT")
	native.FriendsList = view
	view.ScrollBox = CreateFrame("Frame", nil, view)
	view.FilterBar = CreateFrame("Frame", nil, view)
	local input = CreateFrame("EditBox", nil, view.FilterBar, "SearchBoxTemplate")
	input:SetSize(200, 30)
	input:SetPoint("TOPLEFT", view, "TOPLEFT")
	input:EnableMouse(true)
	view.FilterBar.SearchBar = input
	view.RefreshSearchResults = function() end
	local fill = input:CreateTexture(nil, "BACKGROUND")
	fill:SetColorTexture(0.02, 0.02, 0.02, 1)
	fill:SetAllPoints(input)
	local border = CreateFrame("Frame", nil, input)
	border:SetAllPoints(input)
	local top = border:CreateTexture(nil, "BORDER")
	top:SetColorTexture(0.35, 0.35, 0.35, 1)
	top:SetPoint("TOPLEFT", border)
	top:SetPoint("TOPRIGHT", border)
	top:SetHeight(1)
	SocialUIFrame = native
	EllesmereUI = { PanelPP = { GetBorders = function(region) return region == input and border or nil end } }
	BFL.NativeFriendsSearch:Observe(native)
	BFL.NativeFriendsSearch:UpdateLayout()
	assert(BFL.NativeFriendsSearch:IsInputHosted(frame.FriendsTabHeader.SearchBox), "Native search fixture did not attach")
	-- The simulator culls the off-screen parent before painting the hosted child.
	-- Move the empty fixture parent on screen after verifying the real attachment.
	view:ClearAllPoints()
	view:SetPoint("TOPLEFT", frame, "TOPLEFT")
	input.SkinFill, input.SkinBorder = fill, border
end

if showFriendDrag then
	if BFLAppearanceOnboardingFrame then BFLAppearanceOnboardingFrame:Hide() end
	local friends = assert(BFL:GetModule("FriendsList"))
	local db = assert(BFL:GetModule("DB"))
	db:Set("nameFormatPreset", "custom")
	db:Set("nameFormatCustom", "%nickname% (%character%)")
	local externalDragTheme = friendDragTheme == "ellesmereui" or friendDragTheme == "elvui"
	if not externalDragTheme then
		if friendDragTheme == "custom" then
			BFL:GetModule("ThemePalette"):SetCustomColor("controlColor", { r = 0.13, g = 0.09, b = 0.24, a = 1 })
		end
		BFL:GetModule("ThemeManager"):SetTheme(friendDragTheme, "friend-drag-fixture")
	end
	BFL:ForceRefreshFriendsList()
	for _ = 1, 16 do A_Admin.AdvanceTime(0.016) end
	local function FindFriend(parent)
		if not parent:IsVisible() then return end
		if parent.friendData and parent.friendData.type == "bnet" and parent.Name and parent.bflGroupActionUID then
			return parent
		end
		for _, child in ipairs({ parent:GetChildren() }) do
			local row = FindFriend(child)
			if row then return row end
		end
	end
	local row = assert(FindFriend(frame), "No draggable Battle.net fixture row")
	local getTheme = BFL.GetEffectiveTheme
	if externalDragTheme then
		-- Render the integration's palette without loading a third-party addon in the simulator.
		BFL.GetEffectiveTheme = function() return friendDragTheme end
	end
	friends.OnDragStart(row)
	BFL.GetEffectiveTheme = getTheme
	local ghost = assert(friends.activeFriendDrag and friends.activeFriendDrag.ghost, "Friend drag did not show a ghost")
	assert(ghost:IsVisible())
	if ghost.card then
		assert(ghost.text:GetText() == row.Name:GetText(), "The drag name differs from the original row")
		assert(ghost.card:IsShown() == (friendDragTheme == "blizzard"), "The drag preview used the wrong theme surface")
	end
	row:SetScript("OnUpdate", nil)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -32)
	ghost:ClearAllPoints()
	ghost:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 72, -3)
end

if hintStyle then
	assert(BFL:GetModule("NicknameHints")):ShowPreview()
	local hints = assert(BFL:GetModule("FeatureHints"))
	local badge = assert(hints.frame)
	if hintExpanded then badge.more:Click() end
	for _ = 1, 8 do A_Admin.AdvanceTime(0.016) end

	assert(badge:IsVisible() and badge.modern == (hintStyle == "modern"), "Incorrect nickname hint style")
	assert(badge.details:IsVisible() == hintExpanded and not badge.pager:IsVisible(), "Incorrect nickname hint state")
	local scale = badge:GetEffectiveScale()
	local function Edge(region, method)
		return region[method](region) * region:GetEffectiveScale() / scale
	end
	local bounds = hints:GetDockBounds()
	assert(math.abs(badge:GetTop() - Edge(frame, "GetTop")) < 1, "The nickname hint title is misaligned")
	assert(math.abs(badge:GetLeft() - Edge(frame, "GetRight")) < 1, "The nickname hint is no longer docked")
	if hintExpanded and hintStyle == "modern" then
		assert(bounds.tabRight and bounds.tabTop, "The Modern scene has no visible side tabs")
		assert(Edge(badge.details, "GetLeft") >= bounds.tabRight, "The detail area overlaps the side tabs")
		local _, shelf, inner = unpack(badge.nativeBorderClips)
		local gap = Edge(shelf, "GetBottom") - bounds.tabTop
		local transparentGutter = BFL.IsForever and 5 or 2
		assert(gap >= -0.5 and Edge(inner, "GetLeft") >= bounds.tabRight - transparentGutter - 0.5,
			"The native frame overlaps visible side-tab art")
		assert(not inner:IsMouseEnabled(), "The decorative frame intercepts side-tab clicks")
		local shelfMarker = CreateFrame("Frame", "BFLUISimNicknameShelf", frame)
		shelfMarker:SetSize(1, 1)
		shelfMarker:SetPoint("BOTTOMLEFT", shelf, "BOTTOMLEFT")
		shelfMarker:Hide()
	elseif hintExpanded then
		assert(math.abs(Edge(badge.details, "GetLeft") - badge:GetLeft()) < 1, "Legacy details do not align with the card")
	end
	if hintExpanded then
		assert(math.abs(Edge(badge.details, "GetRight") - badge:GetRight()) < 1, "The hint's right edge splits on expansion")
	end
	if hintFade then
		badge.elapsed = badge.displaySeconds
		A_Admin.AdvanceTime(0.5)
		assert(badge:IsVisible() and math.abs(badge:GetAlpha() - 0.5) < 0.05, "The hint is not midway through its fade")
	end
end

if tagScene == "normal" or tagScene == "settings" then
	local friendsUI = BFL:GetModule("FriendsUI")
	friendsUI:SetStyle("modern")
	BFL:GetModule("ThemeManager"):SetTheme("blizzard", "tag-editor-settings-reference")
	assert(friendsUI:IsModernActive(), "The settings comparison requires the Modern layout")
end

local germanTagScene = tagScene == "narrow-dark-de" or tagScene == "settings-dark-de"
local customTagScene = tagScene == "custom" or tagScene == "custom-picker"
if customTagScene then
	BFL:GetModule("FriendsUI"):SetStyle("modern")
	BFL:GetModule("ThemeManager"):SetTheme("custom", "tag-editor-settings-reference")
end
if germanTagScene then
	UseGermanLocale()
	BFL:GetModule("ThemeManager"):SetTheme("dark", "tag-editor-settings-reference")
end
if tagScene == "settings" or tagScene == "settings-dark-de" then
	BFL:GetModule("Settings"):ShowLegacy()
	BFL:GetModule("LegacySettingsReview"):Navigate("tags")
	frame = assert(BetterFriendlistSettingsFrame)
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "CENTER")
	if germanTagScene then
		assert(frame.BFL_DarkBackdrop:IsShown(), "Settings are missing their Dark background")
	else
		assert(frame.BFL_ModernSettingsBackgrounds.body:IsShown(), "Settings are missing their Modern background")
	end
elseif tagScene then
	local tags = assert(BFL:GetModule("FriendTags"))
	local editor = assert(BFL:GetWindow("FriendTagEditor"))
	local german = germanTagScene
	local id = assert(tags:CreateCustomTag(german and "Gemeinsame Schlachtzugsabende" or "Raid Nights"))
	local otherId = assert(tags:CreateCustomTag("Dungeons Together"))
	local textOnlyId
	if tagScene == "normal" then
		textOnlyId = assert(tags:CreateCustomTag("Text Only"))
		assert(tags:SetChipProfile(textOnlyId, { replaceIcon = true, iconMode = "none", iconType = "none", iconValue = false }))
	end
	editor:Show(id)
	frame = editor.frame
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "CENTER")
	if tagScene == "narrow" or german then
		frame:SetSize(german and 490 or 660, 570)
	elseif tagScene == "stacked" then
		frame:SetWidth(850)
	end
	if frame.previewPane then
		-- Drive the size handler explicitly because the simulator may defer OnSizeChanged for scripted resizes.
		if tagScene ~= "normal" then frame:GetScript("OnSizeChanged")(frame, frame:GetWidth(), frame:GetHeight()) end
		for _ = 1, 4 do A_Admin.AdvanceTime(0.016) end
		assert(editor.selectedTagId == id and editor.preview.widgets[1], "The editor did not render the selected tag")
		assert(editor.preview.widgets[1]:IsMouseEnabled() == false, "The preview row is interactive")
		-- Scripted SetText does not dispatch the edit-box hook in the simulator.
		editor:SetFilter("nothing matches")
		assert(#frame.tagRows == 0 and editor.selectedTagId == id, "Filtering changed the current tag")
		editor:SetFilter("")
		assert(#frame.tagRows > 0, "Clearing search did not restore the tag list")
		local sectionRow = frame.sectionRows[1]
		local openCount = #frame.tagRows
		assert(sectionRow.toggle:GetHeight() >= 24 and sectionRow.labelButton:GetWidth() > 40,
			"Section expansion has no usable arrow and label targets")
		assert(sectionRow.toggle.actionLabel == BFL.L.FRIEND_TAGS_EDITOR_SECTION_COLLAPSE, "The expanded section has no localized hover text")
		sectionRow.toggle:GetScript("OnEnter")(sectionRow.toggle)
		sectionRow.toggle:GetScript("OnLeave")(sectionRow.toggle)
		sectionRow.labelButton:Click()
		assert(#frame.tagRows < openCount, "Clicking a section name did not collapse it")
		assert(sectionRow.toggle.actionLabel == BFL.L.FRIEND_TAGS_EDITOR_SECTION_EXPAND, "The collapsed section has no localized hover text")
		sectionRow.toggle:GetScript("OnEnter")(sectionRow.toggle)
		sectionRow.toggle:GetScript("OnLeave")(sectionRow.toggle)
		sectionRow.toggle:Click()
		assert(#frame.tagRows == openCount, "Clicking the arrow did not expand the section")
		for _, header in ipairs(frame.sectionRows) do
			if header.section.id == tags:GetChipProfile(id).section then
				header.visibility:Click()
				assert(editor.selectedTagId == id and editor.preview.empty:GetText() == BFL.L.FRIEND_TAGS_EDITOR_PREVIEW_HIDDEN,
					"Hiding a section changed selection or left its preview visible")
				header.visibility:Click()
				assert(editor.selectedTagId == id and editor.preview.empty:GetText() == "", "Showing the section did not restore its preview")
				break
			end
		end
		local saved = tags:GetChipProfile(id).rowVisible
		editor.editState.rowVisible = false
		editor:MarkDraft()
		assert(tags:GetChipProfile(id).rowVisible == saved, "Preview wrote to the profile")
		assert(editor.preview.empty:GetText() == BFL.L.FRIEND_TAGS_EDITOR_PREVIEW_HIDDEN, "The preview did not show the hidden state")
		editor.editState.rowVisible = saved
		editor:MarkDraft()
		assert(frame.leftPane:IsShown() == (frame:GetWidth() >= 720), "The tag sidebar has the wrong compact layout")
		if german then
			assert(frame.BFL_DarkBackdrop:IsShown(), "Tag Editor is missing the shared Dark background")
			assert(frame.resetTag.Icon:IsVisible() and frame.resetTag.Icon:GetAlpha() > 0
				and frame.removeTag.Icon:IsVisible() and frame.removeTag.Icon:GetAlpha() > 0,
				"The Dark theme hid the compact tag actions")
		end
		if tagScene == "normal" then
			local textOnlyRow
			for _, row in ipairs(frame.tagRows) do if row.tagId == textOnlyId then textOnlyRow = row; break end end
			assert(textOnlyRow and not textOnlyRow.icon:IsShown(), "The text-only tag still has an icon")
			local _, relativeTo, _, offset = textOnlyRow.name:GetPoint(1)
			assert(relativeTo == textOnlyRow and offset == 24, "The text-only tag still reserves an empty icon slot")
			assert(frame.BFL_ModernSettingsBackgrounds.body:IsShown(), "Tag Editor is missing the shared Settings background")
			assert(frame.BFL_ModernSettingsBackgrounds.navigationDivider:IsShown(), "Tag Editor has no navigation divider")
			assert(editor.visibilityHeader.BFL_SectionDivider:IsShown(), "Visibility has no section divider")
			assert(frame.createSection:IsVisible() and not frame.restoreTags:IsShown(), "List actions show the wrong availability")
			local firstSection = frame.sectionRows[1]
			firstSection.visibility:Click()
			assert(firstSection.section.hidden and firstSection.visibility.actionLabel == BFL.L.FRIEND_TAGS_EDITOR_SECTION_SHOW,
				"The section's visibility action did not hide it")
			firstSection.visibility:Click()
			assert(not firstSection.section.hidden, "The section's visibility action did not show it")
			local removedId = frame.tagRows[1].tagId
			assert(tags:SetBlizzardTagRemoved(removedId, true), "The fixture could not remove a Blizzard tag")
			editor:RefreshList()
			assert(frame.restoreTags:IsVisible(), "Restore is missing when a removed tag exists")
			local openMenu = BFL.OpenSimpleContextMenu
			BFL.OpenSimpleContextMenu = function(owner, _, items)
				assert(owner == frame.restoreTags and #items == 1, "Restore did not list the removed tag directly")
				items[1].func()
			end
			frame.restoreTags:Click()
			BFL.OpenSimpleContextMenu = openMenu
			assert(not frame.restoreTags:IsShown() and tags:GetTagDefinition(removedId), "The removed tag was not restored")
			editor:Show(otherId)
			local otherSaved = tags:GetChipProfile(otherId).rowVisible
			editor.editState.rowVisible = not otherSaved
			editor:MarkDraft()
			assert(editor.drafts[otherId], "The second tag has no draft to reset")
			editor:Show(id)
			local otherRow
			for _, row in ipairs(frame.tagRows) do if row.tagId == otherId then otherRow = row; break end end
			assert(otherRow and otherRow.reset:IsVisible() and otherRow.remove:IsVisible(),
				"The unselected tag has no direct actions")
			editor.editState.name = "Unsaved Raid Nights"
			editor:MarkDraft()
			local activeDraft = assert(editor.drafts[id])
			local popup, popupData
			local showPopup = StaticPopup_Show
			local showInput = BFL.ShowInputDialog
			StaticPopup_Show = function(dialog, _, _, data) popup, popupData = dialog, data end
			BFL.ShowInputDialog = StaticPopup_Show
			otherRow.remove:Click()
			assert(popup == "BFL_FRIEND_TAG_EDITOR_DELETE_CUSTOM" and popupData.tagId == otherId and editor.selectedTagId == id,
				"The unselected tag's Delete did not target its own tag")
			frame.createSection:Click()
			assert(popup == "BFL_FRIEND_TAG_EDITOR_CREATE_SECTION", "Create Section did not open directly")
			local sectionRow = frame.sectionRows[1]
			sectionRow.delete:Click()
			assert(popup == "BFL_FRIEND_TAG_EDITOR_DELETE_SECTION" and popupData == sectionRow.section.id,
				"Delete Section did not target its row")
			StaticPopup_Show = showPopup
			BFL.ShowInputDialog = showInput
			assert(editor.drafts[id] == activeDraft and editor.editState.name == "Unsaved Raid Nights",
				"Opening a confirmation changed the current draft")
			otherRow.reset:Click()
			assert(editor.selectedTagId == otherId and editor.editState.rowVisible == otherSaved,
				"The unselected tag's Reset did not reset its own draft")
			assert(editor.drafts[id] and editor.drafts[id].name == "Unsaved Raid Nights", "Reset lost the previous draft")
			editor:Show(id)
			editor:DiscardDraft()
		end
		local first = frame.tagRows[1]
		assert(first:GetLeft() > frame.listContent:GetLeft(), "Tags must remain indented")
		editor:BeginDrag(first, frame.tagRows, first.sectionFirst, first.sectionLast)
		assert(editor.dragState and editor.dragState.ghost:IsShown(), "Dragging a tag did not show the ghost")
		local ghost = editor.dragState.ghost
		editor:CancelDrag()
		assert(not ghost:IsShown(), "Canceling the drag left the ghost visible")
		if frame.back:IsShown() then
			frame.back:Click()
			assert(frame.leftPane:IsShown() and not frame.rightPane:IsShown(), "Back did not restore the tag list")
			for _, row in ipairs(frame.tagRows) do if row.tagId == id then row:Click(); break end end
			assert(frame.rightPane:IsShown() and editor.selectedTagId == id, "The selected tag did not reopen")
		end
		if customTagScene or german then
			local engine = BFL:GetModule("SkinEngine")
			local function CheckEditorSkin()
				local dropdown
				for _, row in ipairs(editor.editorRows) do
					if row.DropDown then dropdown = row.DropDown; break end
				end
				assert(dropdown and math.abs(editor.nameInput:GetLeft() - dropdown:GetLeft()) < 0.5
					and math.abs(editor.nameInput:GetRight() - dropdown:GetRight()) < 0.5,
					"The Name field does not align with the settings control column")
				local left, right = editor.nameInput:GetTextInsets()
				assert(left >= 4 and right >= 4, "The Name text touches its border")
				assert(editor.nameInput.BFL_DarkBackdrop:IsShown() and editor.nameInput.Left:GetAlpha() == 0,
					"The custom tag name still uses native input artwork")
				assert(frame.CloseButton:IsShown() and frame.CloseButton.BFL_DarkIcon,
					"The Tag Editor does not use the shared close icon")
				for _, row in ipairs(editor.editorRows) do
					if row.checkBox then assert(row.checkBox.BFL_DarkBackdrop:IsShown(), "A visibility control lost its theme") end
				end
				for _, button in ipairs({ frame.createSection, frame.resetTag, frame.removeTag,
					frame.sectionRows[1].visibility, frame.sectionRows[1].delete, frame.tagRows[1].reset, frame.tagRows[1].remove }) do
					assert(button.BFL_DarkIcon == button.Icon and button.Icon:GetAlpha() > 0,
						"A list action bypasses the theme icon renderer")
					local _, _, _, alpha = button.BFL_DarkBackdrop:GetBackdropColor()
					assert(alpha == 0, "A compact action has an opaque backdrop")
					engine:ApplyButtonState(button, "hover")
					assert(button.BFL_DarkInteractionState == "hover", "An action lost its hover state")
					engine:ApplyButtonState(button, "down")
					engine:ApplyButtonState(button)
				end
			end
			CheckEditorSkin()
			BFL:GetModule("ThemeManager"):SetTheme("blizzard", "tag-editor-restoration")
			assert(not editor.nameInput.BFL_DarkBackdrop:IsShown() and editor.nameInput.Left:GetAlpha() > 0,
				"Leaving the theme did not restore the native Name field")
			BFL:GetModule("ThemeManager"):SetTheme(customTagScene and "custom" or "dark", "tag-editor-restoration")
			CheckEditorSkin()
		end
	end
	if tagScene == "tag-picker" or tagScene == "custom-picker" then
		editor.iconSelectButton:Click()
		local picker = BFL:GetWindow("IconSelector")
		frame = picker.frame
		assert(frame:IsShown() and frame.customPath:IsShown(), "The picker has no visible custom path option")
		local path = [[Interface\Icons\INV_Misc_QuestionMark]]
		frame.customPath:SetText(path)
		picker:ConfirmCustomPath()
		assert(editor.editState.iconMode == "custom" and editor.editState.customIconPath == path and editor.drafts[id],
			"Custom path did not update the draft")
		assert(tags:GetChipProfile(id).iconValue ~= editor.editState.customIconPath, "Custom path saved before Apply")
		editor.iconSelectButton:Click()
		-- The simulator has no native macro-icon catalog. Keep the production
		-- picker and scrolling logic, supplying enough real BFL icons to overflow.
		local getBlizzardIcons, catalog = picker.GetBlizzardIcons, {}
		local samples = picker:GetBFLIcons()
		assert(#samples > 0, "The picker fixture has no sample icons")
		for index = 1, 180 do catalog[index] = samples[(index - 1) % #samples + 1] end
		picker.GetBlizzardIcons = function() return catalog end
		frame.blizzardButton:Click()
		for _ = 1, 10 do A_Admin.AdvanceTime(0.016) end
		local bar = frame.scroll.ScrollBar
		local scrollbarStyle = BFL:GetModule("ScrollbarStyle")
		local function CheckPickerScrollbar()
			assert(scrollbarStyle:IsModern(bar) and scrollbarStyle.bars[bar]
				and scrollbarStyle.bars[bar].owner == frame.inner, "The picker is not using its registered modern scrollbar")
			assert(bar:GetWidth() == 8 and not bar.BFL_DarkScrollBarSkinned, "The picker scrollbar was rebuilt by a skin")
			local r, g, b = BFL:GetThemeAccentColor()
			for _, widget in ipairs({ bar:GetThumb(), bar.Back, bar.Forward }) do
				assert(not widget.BFL_DarkBackdrop or not widget.BFL_DarkBackdrop:IsShown(), "A picker scrollbar part has replacement chrome")
				if BFL:GetEffectiveTheme() ~= "blizzard" then
					local texture = widget.Texture or widget.Middle
					local tr, tg, tb = texture:GetVertexColor()
					if widget:IsEnabled() then
						assert(math.abs(tr-r) < 0.001 and math.abs(tg-g) < 0.001 and math.abs(tb-b) < 0.001, "The picker scrollbar lost its accent")
					else
						assert(tr == 1 and tg == 1 and tb == 1 and texture:IsDesaturated(), "A disabled picker arrow retained an accent")
					end
				end
			end
		end
		assert(bar:IsShown() and frame.scroll:GetVerticalScrollRange() > 0, "The icon catalog has no scrollable content")
		bar:SetScrollPercentage(0)
		assert(not bar.Back:IsEnabled() and bar.Forward:IsEnabled(), "The picker top arrow states are wrong")
		CheckPickerScrollbar()
		bar:SetScrollPercentage(1)
		assert(bar.Back:IsEnabled() and not bar.Forward:IsEnabled(), "The picker bottom arrow states are wrong")
		CheckPickerScrollbar()
		frame.search:SetText("no-icon-matches-this-search")
		frame.search:GetScript("OnTextChanged")(frame.search)
		for _ = 1, 10 do A_Admin.AdvanceTime(0.016) end
		assert(not bar:IsShown() and frame.scroll:GetVerticalScroll() == 0,
			string.format("Searching left an empty picker scrolled or its scrollbar visible: shown=%s, offset=%.2f, range=%.2f, height=%.2f, content=%.2f",
				tostring(bar:IsShown()), frame.scroll:GetVerticalScroll(), frame.scroll:GetVerticalScrollRange(), frame.scroll:GetHeight(), frame.content:GetHeight()))
		frame.search:SetText("")
		frame.search:GetScript("OnTextChanged")(frame.search)
		for _ = 1, 10 do A_Admin.AdvanceTime(0.016) end
		assert(bar:IsShown(), "Clearing search did not restore the native scrollbar")
		frame.scroll:GetScript("OnMouseWheel")(frame.scroll, -1)
		assert(frame.scroll:GetVerticalScroll() > 0, "The picker no longer scrolls with the mouse wheel")
		bar:SetScrollPercentage(0)
		if customTagScene then
			local function CheckPickerSkin()
				CheckPickerScrollbar()
				assert(frame.BFL_DarkBackdrop:IsShown() and frame.inner.BFL_DarkBackdrop:IsShown(), "The picker shell is unskinned")
				assert(frame.search.BFL_DarkBackdrop:IsShown() and frame.customPath.BFL_DarkBackdrop:IsShown(), "Picker inputs are unskinned")
				assert(frame.close.BFL_DarkBackdrop:IsShown() and frame.customApply.BFL_DarkBackdrop:IsShown(), "Picker buttons are unskinned")
				assert(frame.CloseButton.BFL_DarkIcon:GetTexture() == editor.frame.CloseButton.BFL_DarkIcon:GetTexture(),
					"The picker and editor use different close artwork")
				assert(frame.buttons[1].BFL_DarkBackdrop:IsShown() and frame.buttons[1].icon:GetAlpha() > 0,
					"Picker cell styling hid the icon")
			end
			CheckPickerSkin()
			BFL:GetModule("ThemeManager"):SetTheme("blizzard", "picker-restoration")
			assert(not frame.BFL_DarkBackdrop:IsShown() and frame.search.Left:GetAlpha() > 0,
				"Leaving the theme did not restore the native picker")
			BFL:GetModule("ThemeManager"):SetTheme("custom", "picker-restoration")
			CheckPickerSkin()
		end
		picker.GetBlizzardIcons = getBlizzardIcons
	end
end


if feedbackScene then
	local db = BFL:GetModule("DB")
	local settingsUI = BFL:GetModule("Settings")
	local review
	local themes = BFL:GetModule("ThemeManager")
	if feedbackScene == "window-fonts" or feedbackScene == "input" or feedbackScene == "scroll"
		or ((feedbackScene == "filters" or feedbackScene == "diagnostics" or feedbackScene == "diagnostics-warning"
			or feedbackScene == "behavior" or feedbackScene == "notifications" or feedbackScene == "groups" or feedbackScene == "group-headers"
			or feedbackScene == "format-presets") and narrow) then UseGermanLocale() end
	local function Advance()
		for _ = 1, 10 do A_Admin.AdvanceTime(0.016) end
	end
	local function FindRow(label, optional, section)
		for _, row in ipairs(review.controlRows or {}) do
			for _, name in ipairs(row.BFL_SearchLabels or {}) do
				if name == label and (not section or review.controlSections[row] == section) then return row end
			end
		end
		if not optional then error("Missing setting row " .. tostring(label)) end
	end
	local function FindButton(parent, text)
		if parent:IsVisible() and parent.GetText and parent:GetText() == text and parent:IsObjectType("Button") then return parent end
		for _, child in ipairs({ parent:GetChildren() }) do
			if child:IsVisible() then
				local button = FindButton(child, text)
				if button then return button end
			end
		end
	end

	BFL:GetModule("FriendsUI"):SetStyle("modern")
	if feedbackScene == "groups" then
		db:Set("showFavoritesGroup", false)
		db:Set("enableInGameGroup", true)
		db:Set("hideEmptyGroups", true)
		db:Set("enableRecentlyAddedGroup", false)
	elseif feedbackScene == "format" then
		db:Set("nameFormatPreset", "custom")
		db:Set("infoFormatPreset", "custom")
	elseif feedbackScene == "format-presets" then
		db:Set("nameFormatPreset", "nickname")
		db:Set("infoFormatPreset", "default")
	elseif feedbackScene == "performance" or feedbackScene == "filters" or feedbackScene == "diagnostics"
		or feedbackScene == "diagnostics-warning" or feedbackScene == "behavior" or feedbackScene == "notifications" then
		db:Set("enableBetaFeatures", true)
		db:Set("settingsWindowSize", narrow and { width = 760, height = 620 } or { width = 1170, height = 800 })
	elseif feedbackScene == "skin-tabs" then
		db:Set("enableBetaFeatures", true)
	elseif feedbackScene == "scale" then
		db:Set("settingsWindowSize", narrow and { width = 760, height = 620 } or { width = 1170, height = 800 })
		BetterFriendsFrame:SetSize(410, 400)
	elseif feedbackScene == "scrollbars" then
		db:Set("settingsWindowSize", narrow and { width = 760, height = 620 } or { width = 1170, height = 800 })
		db:Set("customTheme", { accentColor = { r = 0.1, g = 0.8, b = 0.65, a = 1 } })
	elseif feedbackScene == "scroll" or feedbackScene == "skin-hover" then
		db:Set("settingsWindowSize", narrow and { width = 760, height = 620 } or { width = 1170, height = 800 })
	end
	if feedbackScene == "eui-title" then
		local eui = assert(BFL:GetModule("EllesmereUISkin"))
		local function Button(button)
			if button.BFL_FixtureEUIBorder then return end
			button:SetNormalTexture(nil)
			button:SetPushedTexture(nil)
			button:SetHighlightTexture(nil)
			local border = button:CreateTexture(nil, "BACKGROUND")
			border:SetAllPoints()
			border:SetColorTexture(0.30, 0.30, 0.30, 1)
			local fill = button:CreateTexture(nil, "BACKGROUND", nil, 1)
			fill:SetPoint("TOPLEFT", 1, -1)
			fill:SetPoint("BOTTOMRIGHT", -1, 1)
			fill:SetColorTexture(0.02, 0.02, 0.02, 1)
			button.BFL_FixtureEUIBorder = border
		end
		eui.facade = { apiVersion = 1, Button = Button }
		eui.facadeActivated = true
		db:Set("settingsWindowSize", { width = narrow and 760 or 930, height = narrow and 620 or 700 })
		db:Set("settingsPreviewCollapsed", true)
		themes:SetTheme("ellesmereui", "settings-feedback-fixture")
		assert(BFL:GetEffectiveTheme() == "ellesmereui", "EUI fixture did not activate its skin")
	else
		local theme = feedbackScene == "groups" and "blizzard" or "custom"
		if quickJoinSample and not narrow then theme = "blizzard" end
		if feedbackScene == "group-headers" then theme = narrow and "dark" or "blizzard" end
		themes:SetTheme(theme, "settings-feedback-fixture")
	end
	if feedbackScene == "group-headers" then
		if narrow then db:Set("settingsWindowSize", { width = 760, height = 620 }) end
		local groups = BFL:GetModule("Groups")
		assert(groups:Create(narrow and "Freunde aus der Schlachtzugsgruppe" or "Weekend raiders"))
		groups:SetHeaderBackground("favorites", { r = 0.18, g = 0.54, b = 0.78, a = 0.85 })
		local tags = BFL:GetModule("FriendTags")
		tags:SetSetting("enabled", true)
		tags:SetSetting("enableDynamicTagGroups", true)
		assert(tags:CreateCustomTag("Mythic+"))
	end
	if feedbackScene == "groups" then
		-- Let the pending style refresh finish before comparing tag membership with No Group.
		Advance()
		local list, tags = BFL:GetModule("FriendsList"), BFL:GetModule("FriendTags")
		local friend
		for _, candidate in ipairs(list.friendsList) do
			if candidate.type == "wow" then friend = candidate; break end
		end
		assert(friend, "The fixture has no ordinary WoW friend")
		db:Set("enableInGameGroup", false)
		db:SetFriendGroups(tags:GetFriendUID(friend), {})
		tags:SetSetting("enabled", true)
		tags:SetSetting("enableDynamicTagGroups", true)
		local id = assert(tags:CreateCustomTag("External Friends"))
		assert(tags:SetCustomTagForFriend(friend, id, true))
		list:UpdateSettingsCache()
		list:RenderDisplay(true)
		local target = list:GetFriendsForGroup("tag:" .. id)
		assert(#target == 1 and target[1] == friend, "The dynamic tag group lost its friend")
		for _, member in ipairs(list:GetFriendsForGroup("nogroup")) do
			assert(member ~= friend, "A tagged friend is duplicated in No Group")
		end
		assert(list:GetInvitableCount("tag:" .. id) <= #target, "The invite count uses a different group")
		local sectionID = tags:GetChipProfile(id).section
		local editor = BFL:GetWindow("FriendTagEditor")
		editor:Show(id)
		Advance()
		local function SectionVisibilityButton()
			for _, header in ipairs(editor.frame.sectionRows) do
				if header.section.id == sectionID then return header.visibility end
			end
			error("The assigned tag's section has no visibility button")
		end
		local function HasDynamicGroupHeader()
			for _, entry in ipairs(list.cachedDisplayList or {}) do
				if entry.virtualTagGroup and entry.groupId == "tag:" .. id then return true end
			end
			return false
		end
		assert(HasDynamicGroupHeader(), "The fixture has no rendered dynamic group header")
		SectionVisibilityButton():Click()
		Advance()
		assert(not HasDynamicGroupHeader(), "The section button left a stale dynamic group header until another update")
		assert(#list:GetFriendsForGroup("tag:" .. id) == 0, "A hidden section still contributes dynamic group members")
		SectionVisibilityButton():Click()
		Advance()
		assert(HasDynamicGroupHeader(), "Showing a section did not restore its rendered header automatically")
		assert(#list:GetFriendsForGroup("tag:" .. id) == 1, "Showing the section lost its dynamic group")
		editor.frame:Hide()
		tags:SetSetting("enableDynamicTagGroups", false)
		list:UpdateSettingsCache()
		list:RenderDisplay(true)
		local found
		for _, member in ipairs(list:GetFriendsForGroup("nogroup")) do if member == friend then found = true end end
		assert(found, "Disabling dynamic groups did not restore the ungrouped friend")
		db:Set("enableInGameGroup", true)
	end
	settingsUI:ShowLegacy()
	review = assert(BFL:GetModule("LegacySettingsReview"), "Opening Settings did not load the review")
	frame = BetterFriendlistSettingsFrame
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "CENTER")
	if narrow then
		frame:SetSize(760, 620)
		review:Layout()
	end
	if feedbackScene == "eui-title" then
		review:Navigate("behavior")
		Advance()
		local anchor = frame.BFL_SettingsAnchorButton
		local toggle = BFL:GetModule("SettingsPreviewDock").toggle
		assert(anchor:IsVisible() and toggle:IsVisible(), "The EUI title controls are hidden")
		if anchor.BFL_SettingsTitleAction then
			assert(anchor:GetWidth() == toggle:GetWidth() and anchor:GetHeight() == toggle:GetHeight(),
				"The EUI title hit areas differ")
			assert(anchor.Icon:GetWidth() == toggle.Icon:GetWidth() and anchor:GetTop() == toggle:GetTop(),
				"The EUI title glyphs differ in size or alignment")
			assert(not anchor.BFL_FixtureEUIBorder and not toggle.BFL_FixtureEUIBorder,
				"The generic EUI button skin reached a title action")
		end
	elseif feedbackScene == "notifications" then
		if narrow then db:Set("toastStyle", "blizzard") end
		-- Only the simulator substitutes account data. Exercise the real name
		-- formatter and timer before capturing the independent preview.
		local notifications = BFL:GetModule("Notifications")
		local original = C_BattleNet.GetAccountInfoByID
		C_BattleNet.GetAccountInfoByID = function(id)
			if id == 910001 then
				return {
					bnetAccountID = id, isFriend = true, battleTag = "Aster#1234",
					accountName = "Private", note = "Hidden",
					gameAccountInfo = { isOnline = true, characterName = "Selya", clientProgram = "WoW" },
				}
			end
			if original then return original(id) end
		end
		A_Admin.AdvanceTime(6)
		db:Set("toastOnline", "bfl")
		notifications:ApplySettings("toastOnline")
		notifications:Receive("BN_FRIEND_ACCOUNT_ONLINE", 910001, false)
		Advance()
		Advance()
		local card = assert(BetterFriendlistNotificationToast, "Account toast missing")
		local title = card.title:GetText()
		assert(card:IsVisible() and title:find("Aster") and not title:find("#1234")
			and not title:find("Private") and not title:find("Hidden"), "Unsafe or missing account label")
		db:Set("toastOnline", "blizzard")
		notifications:ApplySettings("toastOnline")
		assert(not card:IsShown(), "Account toast remained on screen after returning to Blizzard")
		-- Navigate without changing the settings version. GeneralTab controls
		-- are reused when moving between these pages.
		review:Navigate(narrow and "rows" or "behavior")
		Advance()
		review:Navigate("notifications")
		Advance()
		local online = FindRow(BFL.L.NOTIF_ONLINE)
		assert(online:IsVisible() and not online.BFL_SettingDisabled, "Missing or disabled notification control after navigation")
		review:Navigate("behavior")
		Advance()
		review:Navigate("notifications")
		Advance()
		assert(FindRow(BFL.L.NOTIF_ONLINE):IsVisible(), "Missing notification control on return")
		FindRow(BFL.L.NOTIF_OFFLINE)
		local scene = assert(review.preview.socialSamples.notifications, "No notification sample in Settings")
		local sample = assert(scene.rows[1], "Missing passive notification sample")
		assert(sample ~= card and sample:IsVisible() and not card:IsShown()
			and sample.title:GetText():find("Mira"), "Preview requires a button or used a live account")
		local function Expand(key, open)
			local header = assert(review.sectionRows[key], "Missing notification group: " .. key)
			if (review.toastExpanded[key] == true) ~= open then
				header:Click()
				Advance()
			end
			assert((review.toastExpanded[key] == true) == open, "Group toggle failed: " .. key)
		end
		local function CollapseGroups()
			for _, key in ipairs({ "NOTIF_FRAME", "NOTIF_COLORS", "NOTIF_LINE1", "NOTIF_LINE2", "NOTIF_LINE3" }) do
				Expand(key, false)
			end
			review:ResetScroll()
			Advance()
		end
		assert(not FindRow(BFL.L.NOTIF_WIDTH):IsShown() and not FindRow(BFL.L.NOTIF_LINE1):IsShown()
			and FindRow(BFL.L.NOTIF_SOUND_ONLINE):IsShown(), "Expected compact notification settings on first open")
		local function Summary(key)
			local header = review.sectionRows[key]
			assert(header.summary:IsVisible() and header.summary:GetLeft() >= header.label:GetRight(),
				"Overlapping or missing toast summary: " .. key)
			return header.summary:GetText()
		end
		local function HoverSummary(key)
			local header = review.sectionRows[key]
			header:GetScript("OnEnter")(header)
			assert(BFL_Tooltip:GetOwner() == header and BFL_Tooltip:IsShown(), "Missing summary tooltip: " .. key)
			header:GetScript("OnLeave")(header)
			assert(not BFL_Tooltip:IsShown(), "Stale summary tooltip: " .. key)
		end
		assert(Summary("NOTIF_FRAME"):find("340 × 80", 1, true))
		assert(Summary("NOTIF_COLORS") == BFL.L.SETTINGS_THEME_HEADER)
		for _, chip in ipairs(review.sectionRows.NOTIF_COLORS.chips) do
			assert(chip:IsVisible() and chip:GetHeight() == 13, "Missing theme color in closed group")
		end
		Expand("NOTIF_COLORS", true)
		local picker = FindRow(BFL.L.NOTIF_BORDER_COLOR)
		assert(picker.RefreshAutomaticColor and not picker.currentColor and not picker.resetButton:IsEnabled(),
			"Theme swatch became a manual override")
		if wrapSample then
			-- Exercise the actual Settings button, substituting only the native dialog.
			local originalPicker = BFL.ShowColorPicker
			local change, cancel, expected = nil, nil, { notifications:GetToastSwatch("border", false) }
			BFL.ShowColorPicker = function(r, g, b, _, apply, restore)
				assert(r == expected[1] and g == expected[2] and b == expected[3], "Wrong initial picker color")
				change, cancel = apply, restore
				apply(1, 1, 1)
			end
			picker.colorButton:Click()
			assert(change and not db:Get("toastColors").border, "Opening the picker saved a color")
			change(0.1, 0.3, 0.7)
			assert(picker.currentColor.b == 0.7 and picker.resetButton:IsEnabled(), "Manual color not shown")
			Expand("NOTIF_COLORS", false)
			cancel()
			assert(not db:Get("toastColors").border and not picker.currentColor, "Cancel lost the theme color")
			Expand("NOTIF_COLORS", true)
			picker.colorButton:Click()
			change(0.2, 0.3, 0.6)
			picker.resetButton:Click()
			assert(not db:Get("toastColors").border and not picker.resetButton:IsEnabled(), "Reset saved a theme override")
			BFL.ShowColorPicker = originalPicker
		end
		Expand("NOTIF_COLORS", false)
		review:ResetScroll()
		Advance()
		assert(Summary("NOTIF_LINE1"):find(narrow and "%name%" or "%summary%", 1, true))
		HoverSummary("NOTIF_FRAME")
		HoverSummary("NOTIF_COLORS")
		Expand("NOTIF_FRAME", true)
		Expand("NOTIF_LINE1", true)
		assert(FindRow(BFL.L.NOTIF_WIDTH):IsShown() and FindRow(BFL.L.NOTIF_LINE1):IsShown(),
			"Opening a text line hid the frame controls")
		local originalWidth = db:Get("toastWidth")
		assert(FindRow(BFL.L.NOTIF_WIDTH).Input:GetText() == tostring(originalWidth)
			and FindRow(BFL.L.NOTIF_HEIGHT).Input:GetText() == tostring(db:Get("toastHeight")),
			"Missing saved notification dimensions after navigation")
		-- The dock scales the entire sample to fit. Compare its proportions
		-- independently of the simulator's pixel rounding and effective scale.
		local function HasSampleWidth(width)
			return math.abs(sample:GetWidth() / sample:GetHeight() - width / db:Get("toastHeight")) < 0.1
		end
		local originalScale = sample:GetScale()
		local function Enter(label, text, cancel)
			local box = assert(FindRow(label).Input, "Notification setting is not an input")
			box:SetFocus()
			box:SetText(text)
			box:GetScript(cancel and "OnEscapePressed" or "OnEnterPressed")(box)
			return box:GetText()
		end
		assert(Enter(BFL.L.NOTIF_WIDTH, "500") == "500")
		assert(Enter(BFL.L.NOTIF_HEIGHT, "24", true) == "80" and db:Get("toastHeight") == 80, "Size cancel failed")
		assert(Enter(BFL.L.NOTIF_LINE1, "%character%") == "%character%")
		Advance()
		Advance()
		assert(HasSampleWidth(500) and sample:GetScale() < originalScale, "Preview did not resize to fit its dock")
		local mage = "|c" .. BFL.ClassUtils:GetClassColorHex({ classFile = "MAGE" }) .. "Selya|r"
		assert(sample.title:GetText() == mage and not card:IsShown(), "Preview class color missing or an edit showed a live toast")
		Expand("NOTIF_LINE1", false)
		Expand("NOTIF_FRAME", false)
		assert(Summary("NOTIF_LINE1") == "%character%" and Summary("NOTIF_FRAME"):find("500 × 80", 1, true))
		Expand("NOTIF_FRAME", true)
		Expand("NOTIF_LINE1", true)
		Enter(BFL.L.NOTIF_WIDTH, tostring(originalWidth))
		Enter(BFL.L.NOTIF_LINE1, "%default%")
		Advance()
		Advance()
		assert(HasSampleWidth(originalWidth) and sample.title:GetText():find("Mira"), "Preview did not reset")
		local actions = review.toastTests.buttons
		assert(actions[1]:IsVisible() and actions[2]:IsVisible() and actions[1]:IsMouseEnabled(),
			"Missing or disabled preview actions")
		local function CheckTabs(group)
			local tabs = FindRow(BFL.L.NOTIF_FORMAT_SWITCH, false, "NOTIF_TITLE").tabs
			assert(tabs[1].isTopTab and tabs[2].isTopTab, "Missing native notification tabs")
			assert(math.abs(tabs[1]:GetWidth() - tabs[2]:GetWidth()) < 1 and tabs[1]:GetWidth() >= 119,
				"Native tab width changed on show")
			assert(tabs[group and 2 or 1].LeftActive:IsShown() and tabs[group and 1 or 2]:IsEnabled(),
				"Wrong notification tab selected")
			assert(actions[1]:IsVisible() == not group and actions[2]:IsVisible() == not group
				and (actions[3] and actions[3]:IsVisible() or false) == group, "Wrong test buttons for active tab")
			return tabs
		end
		local function SelectTab(group)
			local tabs = CheckTabs(not group)
			tabs[group and 2 or 1]:Click()
			Advance()
			Advance()
			CheckTabs(group)
		end
		-- Drive both real dropdown implementations in the simulator. The renderer
		-- smoke checks the actual file/SOUNDKIT calls, including the silent Off path.
		local function PickSound(dropdown, value, onOpen)
			if BFL:GetEffectiveTheme() == "blizzard" then
				dropdown:OpenMenu()
				onOpen()
				for _, item in dropdown:GetMenuDescription():EnumerateElementDescriptions() do
					if item:GetData() == value then
						item:Pick(MenuInputContext.MouseButton, "LeftButton")
						dropdown:CloseMenu()
						return
					end
				end
			else
				assert(BFL:GetModule("SkinEngine"):ToggleCustomDropdown(dropdown), "Sound menu did not open")
				onOpen()
				for _, button in ipairs(dropdown.BFL_DarkCustomMenu.Rows) do
					if button.itemValue == value then
						button:Click()
						return
					end
				end
			end
			error("Missing sound option " .. value)
		end
		local function CheckSoundRows(group)
			local labels = group and { BFL.L.NOTIF_SOUND_QUICK_JOIN } or { BFL.L.NOTIF_SOUND_ONLINE, BFL.L.NOTIF_SOUND_OFFLINE }
			for _, row in ipairs(review.controlRows) do
				assert(review.controlSections[row] ~= "NOTIF_SOUNDS" or not row.checkBox, "Redundant sound checkbox")
			end
			for _, label in ipairs(labels) do
				local row = FindRow(label, false, "NOTIF_SOUNDS")
				assert(row.DropDown and not row.BFL_SettingDisabled, "Disabled sound picker " .. label)
				assert(row.BFL_NewBadgeShown, "Missing sound picker badge " .. label)
				local originalSound, selections = notifications.PlayToastSound, {}
				function notifications:PlayToastSound(value)
					selections[#selections + 1] = value
					return originalSound(self, value)
				end
				for i, value in ipairs({ "default", "default", "off" }) do
					PickSound(row.DropDown, value, function()
						assert(#selections == i - 1, "Opening the sound menu triggered playback")
					end)
					assert(#selections == i and selections[i] == value, "Incorrect sound selection count for " .. label)
				end
				notifications.PlayToastSound = originalSound
			end
		end
		CheckTabs(false)
		CheckSoundRows(false)
		assert(not FindRow(BFL.L.TAB_QUICK_JOIN, true) and not FindRow(BFL.L.NOTIF_SOUND_QUICK_JOIN, true),
			"Quick Join controls leaked into presence")
		assert(not FindRow(BFL.L.NOTIF_TEST_ON, true), "Duplicate test row in Settings")
		actions[2]:Click()
		Advance()
		assert(BetterFriendlistNotificationToast:IsShown(), "Missing offline sample toast")
		local liveWidth, liveHeight = card:GetWidth(), card:GetHeight()
		FindRow(BFL.L.NOTIF_EDIT):Click()
		Advance()
		assert(BetterFriendlistNotificationToast.controls:IsVisible(), "Missing placement controls")
		assert(math.abs(card:GetWidth() - liveWidth) < 1 and math.abs(card:GetHeight() - liveHeight) < 1,
			"Placement controls changed toast bounds")
		local cx, cy = card:GetCenter()
		FindButton(card.controls, APPLY):Click()
		Advance()
		assert(db:Get("toastPosition") == "custom" and not card:IsShown(), "Position was not applied")
		actions[1]:Click()
		Advance()
		assert(BetterFriendlistNotificationToast:IsShown(), "Missing sample toast")
		local sx, sy = card:GetCenter()
		assert(math.abs(cx - sx) < 1 and math.abs(cy - sy) < 1, "Saved toast center moved after editing")
		assert(sample:IsVisible() and scene.rows[1] == sample, "Live sample replaced the Settings preview")
		if not narrow then
			local savedX, savedY = db:Get("toastX"), db:Get("toastY")
			FindRow(BFL.L.NOTIF_EDIT):Click()
			Advance()
			FindButton(card.controls, RESET):Click()
			assert(db:Get("toastPosition") == "custom", "Reset saved before Apply")
			FindButton(card.controls, APPLY):Click()
			Advance()
			assert(db:Get("toastPosition") == "chat" and db:Get("toastX") == savedX and db:Get("toastY") == savedY,
				"Reset did not reattach to chat while preserving the previous custom position")
		end
		CheckTabs(false)
		SelectTab(true)
		assert(not FindRow(BFL.L.NOTIF_ONLINE, true) and not FindRow(BFL.L.NOTIF_SOUND_ONLINE, true)
			and not FindRow(BFL.L.NOTIF_OFF_COLOR, true), "Presence controls leaked into Quick Join")
		local quickRow = FindRow(BFL.L.TAB_QUICK_JOIN)
		assert(quickRow:IsVisible() and not quickRow.BFL_SettingDisabled, "Quick Join controls depend on live availability")
		assert((quickRow.BFL_SettingGuide[1][2]:find(BFL.L.NOTIF_QUICK_JOIN_UNAVAILABLE, 1, true) ~= nil)
			== not quickJoinSample, "Quick Join availability help does not match the current state")
		CheckSoundRows(true)
		assert(FindRow(BFL.L.NOTIF_WIDTH):IsShown() and FindRow(BFL.L.NOTIF_LINE1):IsShown(),
			"Tab switch lost expanded groups")
		Expand("NOTIF_COLORS", true)
		assert(FindRow(BFL.L.NOTIF_QUICK_JOIN_COLOR):IsShown(), "Missing Quick Join accent")
		Expand("NOTIF_COLORS", false)
		Enter(BFL.L.NOTIF_WIDTH, "396")
		Advance()
		assert(db:Get("toastQuickJoinWidth") == 396 and db:Get("toastWidth") == originalWidth
			and sample.detail:GetText() == BFL.L.ACTIVITY_DUNGEON, "Quick Join dimensions or sample are shared")
		FindRow(BFL.L.NOTIF_EDIT):Click()
		Advance()
		assert(card.controls:IsVisible() and card.detail:GetText() == BFL.L.ACTIVITY_DUNGEON, "Wrong position editor")
		FindButton(card.controls, CANCEL):Click()
		Advance()
		if narrow then
			local dock = BFL:GetModule("SettingsPreviewDock")
			dock:SetCollapsed(true)
			Advance()
			assert(review.helpTooltips and not review.preview:IsVisible() and actions[3]:IsVisible()
				and review.toastTests:GetParent() == review.frame.MainInset, "Collapsed preview lost the test buttons")
			actions[3]:Click()
			Advance()
			assert(card:IsVisible() and card.detail:GetText() == BFL.L.ACTIVITY_DUNGEON and not card.quickJoin,
				"Collapsed Quick Join test did not show a fictional group")
			dock:SetCollapsed(false)
			Advance()
			assert(review.toastTests:GetParent() == review.preview and actions[3]:IsVisible(),
				"Test actions did not return to the expanded preview")
		end
		actions[3]:Click()
		Advance()
		assert(card:IsVisible() and card.detail:GetText() == BFL.L.ACTIVITY_DUNGEON and not card.quickJoin,
			"Quick Join test should show fictional data without a clickable group")
		review:ShowSettingHelp(FindRow(BFL.L.NOTIF_SOUND_QUICK_JOIN), 1)
		Advance()
		assert(sample.detail:GetText() == BFL.L.ACTIVITY_DUNGEON, "Quick Join sound has the wrong sample")
		review:Navigate("notifications", { key = "NOTIF_OFF_COLOR", section = "NOTIF_COLORS" })
		Advance()
		CheckTabs(false)
		assert(FindRow(BFL.L.NOTIF_OFF_COLOR):IsShown(), "Search did not reveal the collapsed offline accent")
		review:ShowSettingHelp(FindRow(BFL.L.NOTIF_OFF_COLOR), 1)
		Advance()
		assert(sample.detail:GetText() ~= BFL.L.ACTIVITY_DUNGEON, "Color preview kept a stale group")
		review:Navigate("notifications", { key = "NOTIF_SOUND_QUICK_JOIN", section = "NOTIF_SOUNDS" })
		Advance()
		CheckTabs(true)
		assert(FindRow(BFL.L.NOTIF_WIDTH).Input:GetText() == "396", "Lost Quick Join width")
		SelectTab(false)
		assert(FindRow(BFL.L.NOTIF_WIDTH).Input:GetText() == tostring(originalWidth), "Lost presence width")
		Expand("NOTIF_LINE2", true)
		Expand("NOTIF_LINE3", true)
		for i = 1, 3 do
			local previous = review.sectionRows["NOTIF_LINE" .. i]
			for _, prefix in ipairs({ "LINE", "WRAP", "SIZE", "FLAGS", "COLOR" }) do
				local row = FindRow(BFL.L["NOTIF_" .. prefix .. i])
				assert(row:IsShown() and previous:GetBottom() + 1 >= row:GetTop(), "Misplaced control: " .. prefix .. i)
				previous = row
			end
		end
		notifications:Clear()
		if not quickJoinSample then CollapseGroups() end
		if wrapSample then
			local function WrapRow(index)
				return FindRow(BFL.L["NOTIF_WRAP" .. index], false, "NOTIF_TEXT")
			end
			local function CheckWrap(group)
				local prefix = group and "toastQuickJoin" or "toast"
				Enter(BFL.L.NOTIF_WIDTH, "260")
				Enter(BFL.L.NOTIF_HEIGHT, "56")
				Enter(BFL.L.NOTIF_LINE2, group and "%activity% · %queue% · %roles% · %name%" or "%game% · %activity% · %character% · %name%")
				Advance()
				for i = 1, 3 do
					assert(WrapRow(i).checkBox and not db:Get(prefix .. "Wrap" .. i), "Unexpected wrap setting")
				end
				local short = sample:GetHeight()
				WrapRow(2).checkBox:Click()
				Advance()
				Advance()
				assert(db:Get(prefix .. "Wrap2") and sample:GetHeight() > short,
					"Long text did not grow: " .. short .. " -> " .. sample:GetHeight() .. " / " .. sample.detail:GetStringHeight())
				assert(db:Get(prefix .. "Height") == 56 and sample.detail:GetWidth() < sample:GetWidth(),
					"Wrapping changed saved size or exceeded text bounds")
				WrapRow(2).checkBox:Click()
				Advance()
				assert(sample:GetHeight() == short, "Disabling wrap retained extra height")
				WrapRow(2).checkBox:Click()
				Advance()
			end
			CheckWrap(false)
			SelectTab(true)
			CheckWrap(true)
			CollapseGroups()
			assert(Summary("NOTIF_LINE2"):find("%queue%", 1, true))
			assert(Summary("NOTIF_LINE3"):find("%queue% · %roles%", 1, true))
			HoverSummary("NOTIF_LINE2")
			db:Set(narrow and "toastColors" or "toastQuickJoinColors", {
				border = { r = 0.3, g = 0.55, b = 0.9 }, online = { r = 0.1, g = 0.9, b = 0.3 },
				offline = { r = 0.9, g = 0.35, b = 0.25 },
			})
			review:Navigate("notifications", { key = "NOTIF_WRAP2", section = "NOTIF_TEXT", toastQuickJoin = not narrow })
			Advance()
			Advance()
			CheckTabs(not narrow)
			local colors = review.sectionRows.NOTIF_COLORS
			assert(Summary("NOTIF_COLORS") == BFL.L.SETTINGS_THEME_CUSTOM and colors.chips[3]:IsVisible()
				and colors.chips[4]:IsVisible() == narrow, "Incorrect colors on collapsed tab")
			HoverSummary("NOTIF_COLORS")
			assert(not review.sectionRows.NOTIF_LINE2.summary:IsShown(), "Duplicate line format on expanded group")
			assert(WrapRow(2):IsShown() and WrapRow(2).checkBox:GetChecked() and not WrapRow(1):IsShown()
				and not WrapRow(3):IsShown(), "Search did not restore just the requested line")
			review:ShowSettingHelp(WrapRow(2), 1)
			Advance()
			if lineSample then
				local prefix = narrow and "toast" or "toastQuickJoin"
				CollapseGroups()
				db:Set(prefix .. "Height", 110)
				db:Set(prefix .. "Size1", 28)
				db:Set(prefix .. "Size2", 16)
				db:Set(prefix .. "Size3", 11)
				db:Set(prefix .. "FontFlags1", "OUTLINE")
				db:Set(prefix .. "FontFlags2", "THICKOUTLINE")
				db:Set(prefix .. "FontFlags3", "NONE")
				db:Set(prefix .. "FontShadow", true)
				db:Set(prefix .. "Line1", "fmt:%name%")
				db:Set(prefix .. "Line2", narrow and "fmt:%character% · %game% · %activity% · %name%"
					or "fmt:%activity% · %queue% · %roles% · %name%")
				db:Set(prefix .. "Colors", { line1 = { r = 1, g = 0.72, b = 0.2 }, line2 = { r = 0.25, g = 0.83, b = 1 } })
				if narrow then db:Set(prefix .. "Border", "thin") end
				review:Navigate("notifications", { toastQuickJoin = not narrow })
				Advance()
				Advance()
				-- The simulator's native scroll range includes recycled hidden rows.
				review.scroll:SetVerticalScroll(math.max(0, review.controlsHeight - review.scroll:GetHeight()))
				Advance()
				HoverSummary("NOTIF_LINE2")
				assert(Summary("NOTIF_LINE1") == "%name%" and Summary("NOTIF_LINE2"):find("%activity%", 1, true))
			end
		elseif quickJoinSample then
			for i = 1, 3 do
				assert(FindRow(BFL.L["NOTIF_FLAGS" .. i], false, "NOTIF_FONTS").DropDown, "Missing line font flags")
				FindRow(BFL.L["NOTIF_LINE" .. i], false, "NOTIF_TEXT")
			end
			local function PinFields(index)
				review:ToggleSettingHelpPin(FindRow(BFL.L["NOTIF_LINE" .. index]), 1)
				Advance()
				local panel = assert(review.formatFieldsPanel, "Missing toast format fields")
				if not review.formatFieldsExpanded then panel.header:Click() end
				Advance()
				return panel
			end
			local panel = PinFields(1)
			assert(panel.rows[1].token:GetText() == "%default%" and panel.rows[4].token:GetText() == "%character%"
				and panel.rows[5].token:GetText() == "%game%" and panel.rows[6].token:GetText() == "%activity%"
				and review.guideEntry[2]:find("%summary%", 1, true), "Missing presence format fields")
			Enter(BFL.L.NOTIF_LINE1, "%name% (%game%)")
			Enter(BFL.L.NOTIF_LINE2, "%activity%")
			Advance()
			assert(sample.detail:GetText() == BFL.L.SETTINGS_LEGACY_SAMPLE_ZONE, "Missing Battle.net activity sample")
			Enter(BFL.L.NOTIF_LINE2, "")
			Enter(BFL.L.NOTIF_LINE3, "")
			Enter(BFL.L.NOTIF_HEIGHT, "24")
			Advance()
			Advance()
			assert(sample.title:GetText():find("Mira (World of Warcraft)", 1, true)
				and not sample.detail:IsShown() and not sample.status:IsShown()
				and math.abs(sample:GetWidth() / sample:GetHeight() - originalWidth / 24) < 0.3,
				"Compact one-line custom format was not reflected in the preview")
			SelectTab(true)
			assert(not review.pinnedGuideID and sample.detail:GetText() == BFL.L.ACTIVITY_DUNGEON and sample.status:IsShown()
				and sample.status:GetText():find(BFL.L.FRIEND_TAGS_BLIZZARD_TANK, 1, true), "Stale pin or preview")
			panel = PinFields(1)
			assert(panel.rows[3].token:GetText() == "%activity%" and panel.rows[5].token:GetText() == "%roles%"
				and review.guideEntry[2]:find(BFL.L.TAB_QUICK_JOIN, 1, true), "Missing Quick Join fields")
			Enter(BFL.L.NOTIF_LINE3, "%roles%", true)
			local box = FindRow(BFL.L.NOTIF_LINE1).Input
			box:SetFocus()
			box:SetText("%name% · %status%")
			SelectTab(false)
			assert(FindRow(BFL.L.NOTIF_LINE1).Input:GetText() == "%name% (%game%)" and not sample.detail:IsShown(),
				"Lost presence format")
			SelectTab(true)
			local group = CheckTabs(true)[2]
			if narrow then
				assert(group.BFL_DarkTabButton and BFL:GetModule("SkinEngine"):IsTabSelected(group),
					"Custom theme did not follow the active tab")
			else
				assert(group.LeftActive:IsShown() and group.LeftActive:GetAlpha() > 0, "Missing Blizzard tab artwork")
			end
			assert(FindRow(BFL.L.NOTIF_LINE1).Input:GetText() == "%name% · %status%" and sample.title:GetText():find(BFL.L.TAB_QUICK_JOIN, 1, true)
				and db:Get("toastQuickJoinLine3") == "auto" and db:Get("toastLine3") == "none", "Lost group format or Escape")
			PinFields(3)
			assert(review.guideEntry[2]:find("%queue% · %roles%", 1, true), "Missing group default description")
		elseif not narrow then
			local picker = FindRow(BFL.L.NOTIF_SOUND_OFFLINE)
			assert(not picker.BFL_SettingDisabled and db:Get("toastSoundOffline") == "off"
				and db:Get("toastSoundOnline") == "off" and db:Get("toastSoundQuickJoin") == "off", "Sound defaults changed")
			review:ShowSettingHelp(picker, 1)
			Advance()
			assert(sample.title:GetText():find("offline"), "Offline sound has the wrong sample")
		end
		C_BattleNet.GetAccountInfoByID = original
	elseif feedbackScene == "diagnostics" or feedbackScene == "diagnostics-warning" or feedbackScene == "behavior" then
		review:Navigate(feedbackScene == "behavior" and "behavior" or "advanced")
		Advance()
		if feedbackScene == "diagnostics-warning" then
			local row = FindRow(BFL.L.SETTINGS_SHOW_BLIZZARD)
			assert(row.checkBox, "The diagnostic setting is not a checkbox")
			row.checkBox:Click()
			Advance()
			assert(db:Get("showBlizzardOption", false) == false, "The diagnostic setting enabled before confirmation")
			assert(StaticPopup_Visible("BETTERFRIENDLIST_BLIZZARD_DIAGNOSTICS_CONFIRM"), "The diagnostic warning did not appear")
		end
	elseif feedbackScene == "group-headers" then
		review:Navigate("headers")
		Advance()
		local groups = BFL:GetModule("Groups")
		local function FindGroup(id)
			for _, row in ipairs(review.controlRows) do
				if row.BFL_SettingIdentity == id then return row end
			end
			error("Missing group row " .. id)
		end
		local first = FindRow(BFL.L.SETTINGS_GROUP_HEADER_BACKGROUND)
		assert(first.backgroundColorButton and first.BFL_NewBadgeShown, "Missing inline group background or NEW badge")
		local custom, other, tag
		for _, row in ipairs(review.controlRows) do
			local id = row.BFL_SettingIdentity
			if row.backgroundColorButton then
				local slot = row.colorButton and 5 or 2
				assert(row.BFL_SettingSlotRects[slot] == row.backgroundColorButton
					and row.BFL_NewSettingIDs[slot] == "groupHeaderBackgrounds", "Wrong background help target")
				assert(row.backgroundColorButton:GetRight() < row.renameButton:GetLeft(), "Background covers edit")
				if row.arrowColorButton then
					assert(row.arrowColorButton:GetRight() < row.backgroundColorButton:GetLeft(), "Overlapping swatches")
				end
				if id:match("^tag:") then tag = id end
				if row.deleteButton and not other then
					if custom then other = id else custom = id end
				end
			elseif row.BFL_GroupOrderAtlas then
				assert(not row.orderIndex, "A group has no background picker")
			end
		end
		assert(custom and other and tag, "Missing custom or tag groups")
		local showPicker, change, cancel = BFL.ShowColorPicker
		BFL.ShowColorPicker = function(r, g, b, a, apply, restore)
			change, cancel = apply, restore
			apply(r, g, b, 0)
		end
		local button = FindGroup(custom).backgroundColorButton
		button:Click()
		change(1, 1, 1, 1)
		assert(not groups:GetHeaderBackground(custom), "An unchanged picker saved an override")
		change(0.25, 0.5, 1, 0)
		assert(groups:GetHeaderBackground(custom).a == 0 and button.currentColor.a == 0, "Lost zero opacity")
		local catalog = groups:GetDisplayGroups()
		local _, _, rows = groups:GetDisplayOrder(catalog)
		assert(groups:MoveOrderEntry(rows, catalog[custom], catalog[other], true))
		groups:SaveOrderRows(rows)
		settingsUI:RefreshGroupsTab()
		Advance()
		assert(FindGroup(other).backgroundColorButton == button, "Reorder did not exercise button reuse")
		change(1, 0, 0, 0.5)
		assert(not button.currentColor and not groups:GetHeaderBackground(other)
			and FindGroup(custom).backgroundColorButton.currentColor.a == 0.5, "Color followed the button after reorder")
		cancel()
		assert(not groups:GetHeaderBackground(custom) and not FindGroup(custom).backgroundColorButton.currentColor,
			"Cancel failed to restore the automatic background")
		local favorite = FindGroup("favorites").backgroundColorButton
		favorite:Click()
		change(1, 0, 0, 1)
		cancel()
		assert(favorite.currentColor.a == 0.85 and groups:GetHeaderBackground("favorites").r == 0.18,
			"Cancel failed to restore the saved background")
		local tagButton = FindGroup(tag).backgroundColorButton
		tagButton:Click()
		change(0, 1, 0, 1)
		assert(groups:GetHeaderBackground(tag).g == 1 and review.sampleGroupID == tag, "Wrong tag or preview target")
		tagButton:Click("RightButton")
		assert(not groups:GetHeaderBackground(tag) and not tagButton.currentColor, "Right-click did not restore tag color")
		BFL.ShowColorPicker = showPicker
		assert(groups:MoveOrderEntry(rows, catalog[custom], catalog[other], false))
		groups:SaveOrderRows(rows)
		review:ShowResults(BFL.L.SETTINGS_GROUP_HEADER_BACKGROUND)
		for _, result in ipairs(review.listButtons) do
			if result:IsShown() and result.settingHit and result.settingHit.key == "SETTINGS_GROUP_HEADER_BACKGROUND" then
				result:Click()
				break
			end
		end
		Advance()
		first = FindRow(BFL.L.SETTINGS_GROUP_HEADER_BACKGROUND)
		assert(review.focusedRow == first and review.guideEntry == first.BFL_SettingGuide[5],
			"Search missed the inline picker")
		assert(review.guideEntry[2] == BFL.L.SETTINGS_GROUP_HEADER_BACKGROUND_DESC, "Background help repeats group instructions")
		review:ToggleSettingHelpPin(first, 5)
		assert(review.pinnedGuideID == review.guideEntry[5], "Pinned the wrong group control")
		review:ToggleSettingHelpPin(first, 5)
		review:ClearFocus()
		review.scroll:SetVerticalScroll(0)
		Advance()
		if smartScene then
			local smart = FindGroup(smartID)
			assert(smart and smart.backgroundColorButton and smart.renameButton and not smart.deleteButton
				and smart.colorButton and smart.countColorButton and smart.arrowColorButton, "Missing Smart Group controls")
			local original, picker, rgb = ColorPickerFrame
			ColorPickerFrame = {
				Hide = function() end,
				SetupColorPickerAndShow = function(_, info) picker = info end,
				GetColorRGB = function() return unpack(rgb) end,
				GetColorAlpha = function() return 0.75 end,
			}
			local function SetSwatch(button, values)
				rgb = values
				button:Click()
				picker.swatchFunc()
				button:Click()
				assert(picker.r == rgb[1] and picker.g == rgb[2] and picker.b == rgb[3] and picker.opacity == 0.75,
					"Smart Group picker did not reopen with the saved color")
			end
			SetSwatch(smart.colorButton, { 0.25, 1, 0.75 })
			smart.countColorButton:Click("RightButton")
			assert(groups:GetHeaderStyle(smartID).countColor.r == 0.25, "Count reset did not copy the header color")
			SetSwatch(smart.countColorButton, { 1, 0.75, 0.25 })
			SetSwatch(smart.arrowColorButton, { 0.5, 0.75, 1 })
			rgb = { 0.75, 0, 0 }
			picker.swatchFunc()
			picker.cancelFunc({ r = picker.r, g = picker.g, b = picker.b, a = picker.opacity })
			local style = groups:GetDisplayGroups()[smartID]
			assert(style.color.r == 0.25 and style.countColor.r == 1 and style.arrowColor.r == 0.5
				and not groups:Get(smartID), "Smart Group colors are not independent")
			ColorPickerFrame = original
			smart.renameButton:Click()
			Advance()
			local draft = assert(settingsUI:GetQuickFilterDraft(), "Editing a group did not open its QuickFilter")
			assert(review.route == "filters" and draft.id == smartFilter and draft.smartGroup and not draft.visible,
				"Wrong filter or visibility after editing from Group Order")
			review:Navigate("headers")
			Advance()
			review:PreviewGroup(smartID)
			Advance()
			local preview
			for _, widget in ipairs(review.sampleWidgets) do
				local entry = widget.elementData
				if entry and entry.groupId == smartID and entry.sampleColors then preview = entry.sampleColors end
			end
			assert(preview and preview.color.r == 0.25 and preview.countColor.r == 1 and preview.arrowColor.r == 0.5
				and preview.arrowColor.a == 0.75, "The preview lost the Smart Group colors or opacity")
		end
	elseif feedbackScene == "groups" then
		review:Navigate("automatic")
		Advance()
		local function HasSubpage(route)
			for _, row in ipairs(review.subButtons) do
				if row.route == route and row:IsShown() then return true end
			end
			return false
		end
		assert(not HasSubpage("filters"), "Beta opt-out leaves QuickFilter & Sorter visible")
		review:Navigate("filters")
		Advance()
		assert(review.route == "advanced", "A hidden beta deep link does not lead to the beta opt-in")
		FindRow(BFL.L.SETTINGS_BETA_FEATURES_ENABLE).checkBox:Click()
		Advance()
		review:Navigate("automatic")
		Advance()
		assert(HasSubpage("filters"), "Beta opt-in does not reveal QuickFilter & Sorter")
		review:Navigate("advanced")
		Advance()
		FindRow(BFL.L.SETTINGS_BETA_FEATURES_ENABLE).checkBox:Click()
		Advance()
		review:Navigate("automatic")
		Advance()
		assert(not HasSubpage("filters"), "Beta opt-out does not remove QuickFilter & Sorter again")
		local L = BFL.L
		local inGame = FindRow(L.GROUP_INGAME)
		local mode = FindRow(L.SETTINGS_INGAME_MODE_LABEL)
		local followsGroup = false
		for i = 1, mode:GetNumPoints() do
			local point, relative = mode:GetPoint(i)
			if point == "TOP" and relative == inGame then followsGroup = true end
		end
		assert(followsGroup, "In-Game mode is not immediately below its group switch")
		inGame.checkBox:Click()
		Advance()
		assert(not FindRow(L.SETTINGS_INGAME_MODE_LABEL, true), "In-Game mode is visible with its group off")
		FindRow(L.GROUP_INGAME).checkBox:Click()
		Advance()
		assert(FindRow(L.SETTINGS_INGAME_MODE_LABEL).DropDown:IsEnabled(), "In-Game mode is disabled with its group on")
		assert(not FindRow(L.SETTINGS_RECENTLY_ADDED_DURATION_UNIT, true) and not FindRow(L.SETTINGS_RECENTLY_ADDED_DURATION_VALUE, true),
			"Recently Added duration fields are visible with their group off")
		FindRow(L.GROUP_RECENTLY_ADDED).checkBox:Click()
		Advance()
		assert(FindRow(L.SETTINGS_RECENTLY_ADDED_DURATION_UNIT).DropDown:IsEnabled(), "Duration Unit is disabled with its group on")
		assert(FindRow(L.SETTINGS_RECENTLY_ADDED_DURATION_VALUE).Input:IsNumeric(), "Duration Value accepts letters")
		FindRow(L.GROUP_RECENTLY_ADDED).checkBox:Click()
		Advance()
		assert(review.previewNote:IsShown() and review.previewNote:GetText():find(BFL.L.GROUP_NO_GROUP, 1, true),
			"The preview does not name its hidden empty group")
		if narrow then
			local anchor = frame.BFL_SettingsAnchorButton
			local toggle = BFL:GetModule("SettingsPreviewDock").toggle
			assert(anchor:GetWidth() == toggle:GetWidth() and anchor:GetHeight() == toggle:GetHeight(),
				"Blizzard title buttons do not have matching dimensions")
			for _, action in ipairs({ anchor, toggle }) do
				local highlight = action:GetHighlightTexture()
				assert(not highlight or highlight:GetAlpha() == 0, "Native highlight is visible on the Blizzard title action")
			end
			local _, anchorY, _, anchorHeight = BFL.WindowGeometry:GetRect(anchor)
			local _, toggleY, _, toggleHeight = BFL.WindowGeometry:GetRect(toggle)
			assert(math.abs(anchorY + anchorHeight / 2 - toggleY - toggleHeight / 2) < 1,
				"Blizzard title buttons do not share the same centerline")
		end
		local friendsList = BFL:GetModule("FriendsList")
		if friendsList and friendsList.IsTertiarySortEnabled then
			assert(not db:Get("enableBetaFeatures"), "The standard controls must be tested with Beta Features off")
			assert(FindRow(L.SORT_PRIMARY_LABEL).DropDown:IsEnabled(), "Primary Sort is missing with Beta Features off")
			assert(FindRow(L.SORT_SECONDARY_LABEL).DropDown:IsEnabled(), "Secondary Sort is missing with Beta Features off")
			assert(FindRow(L.SETTINGS_QUICK_FILTER).DropDown:IsEnabled(), "QuickFilter is missing with Beta Features off")
			assert(not FindRow(BFL.L.SORT_TERTIARY_LABEL, true), "The criterion is visible before opting into tertiary sorting")
			local toggle = FindRow(BFL.L.SETTINGS_ENABLE_TERTIARY_SORT)
			assert(toggle.checkBox, "Tertiary sort opt-in is missing")
			toggle.checkBox:Click()
			Advance()
			assert(db:Get("enableTertiarySort") and not FindRow(BFL.L.SORT_TERTIARY_LABEL).BFL_SettingDisabled,
				"Turning on tertiary sorting did not enable the sorter")
			local tertiary = FindRow(BFL.L.SORT_TERTIARY_LABEL)
			assert(tertiary.DropDown:IsEnabled(), "The active tertiary dropdown is disabled")
			assert(FindRow(BFL.L.SETTINGS_ENABLE_TERTIARY_SORT).BFL_NewBadgeShown and tertiary.BFL_NewBadgeShown,
				"Third sort settings are missing their New badges")
			assert(tertiary.BFL_SettingGuide[1][2]:find(BFL.L.SORT_TERTIARY_DESC, 1, true),
				"Third sort help uses the primary and secondary description")
			local expected = {}
			local secondary = FindRow(BFL.L.SORT_SECONDARY_LABEL)
			for _, id in ipairs(secondary.BFL_ComparisonChoices.values) do
				if id ~= friendsList.secondarySort then expected[#expected + 1] = id end
			end
			assert(table.concat(tertiary.BFL_ComparisonChoices.values, ",") == table.concat(expected, ","),
				"Tertiary does not offer exactly the remaining secondary choices in order")
		end
	elseif feedbackScene == "theme" then
		review:Navigate("theme")
		Advance()
		if BFL:GetEffectiveTheme() == "msuf" then
			local engine = BFL:GetModule("SkinEngine")
			assert(engine:IsMSUFControl(frame.CloseButton, "close"), "The Settings close button missed the MSUF skin")
		else
			assert(review.sectionRows.SETTINGS_THEME_CUSTOM_HEADER:IsVisible(), "Custom settings are hidden after choosing Custom")
			assert(not review.detailsOpen and review.detailsButton.label:GetText() == BFL.L.SETTINGS_THEME_BROKER_TOOLTIP_HEADER,
				"The theme's collapsed options have the wrong label")
			settingsUI:OnThemeChanged("dark")
			Advance()
			assert(review.sectionRows.SETTINGS_THEME_DARK_HEADER:IsVisible(), "Dark settings are hidden after choosing Dark")
			settingsUI:OnThemeChanged("custom")
			Advance()
		end
	elseif feedbackScene == "format-presets" then
		local L = BFL.L
		review:Navigate("rows", { key = "SETTINGS_NAME_FORMAT_HEADER" })
		Advance()
		local function CheckVisibility(nameVisible, infoVisible)
			assert(FindRow(L.SETTINGS_NAME_FORMAT_TOOLTIP):IsVisible() == nameVisible, "Name field does not follow its preset")
			assert(FindRow(L.SETTINGS_INFO_FORMAT_TOOLTIP):IsVisible() == infoVisible, "Info field does not follow its preset")
			for _, label in ipairs({ L.SETTINGS_FORMAT_COLOR_FIELD, L.SETTINGS_FORMAT_FIELD_COLOR }) do
				assert(FindRow(label, false, "SETTINGS_NAME_FORMAT_HEADER"):IsVisible() == nameVisible,
					"Name field colors do not follow the Name preset")
				assert(FindRow(label, false, "SETTINGS_INFO_FORMAT_HEADER"):IsVisible() == infoVisible,
					"Info field colors do not follow the Info preset")
			end
		end
		local function SelectPreset(label, value)
			local menu = FindRow(label).DropDown.BFL_DarkDropdownData
			menu.onSelect(value)
			menu.setText(value)
			Advance()
		end
		local function OpenFormatSearch(key, expectedLabel)
			review:ShowResults(L[key])
			for _, button in ipairs(review.listButtons) do
				if button:IsShown() and button.settingHit and button.settingHit.key == key then
					button:Click()
					Advance()
					assert(review.focusedRow == FindRow(expectedLabel), "Format search focused the wrong control")
					return
				end
			end
			error("Missing format search result " .. key)
		end
		CheckVisibility(false, false)
		assert(not db:Get("showFriendLocalTime"), "Local time must default off")
		FindRow(L.SETTINGS_SHOW_FRIEND_LOCAL_TIME).checkBox:Click()
		assert(db:Get("showFriendLocalTime") == true, "The Local Time option did not enable the clock")
		FindRow(L.SETTINGS_SHOW_FRIEND_LOCAL_TIME).checkBox:Click()
		assert(db:Get("showFriendLocalTime") == false, "The Local Time option did not disable the clock")
		OpenFormatSearch("SETTINGS_NAME_FORMAT_TOOLTIP", L.SETTINGS_NAME_FORMAT_HEADER)
		OpenFormatSearch("SETTINGS_INFO_FORMAT_TOOLTIP", L.SETTINGS_INFO_FORMAT_HEADER)
		for _, preset in ipairs({ L.SETTINGS_NAME_FORMAT_HEADER, L.SETTINGS_INFO_FORMAT_HEADER }) do
			local help = FindRow(preset).BFL_SettingGuide[1][2]
			assert(help:find(narrow and "Benutzerdefiniert" or "Choose Custom", 1, true), "Preset help is missing the Custom hint")
		end
		SelectPreset(L.SETTINGS_NAME_FORMAT_HEADER, "custom")
		CheckVisibility(true, false)
		local nameValue, infoValue = "%nickname% · %character%", "%zone% · %level%"
		local name = FindRow(L.SETTINGS_NAME_FORMAT_TOOLTIP).Input
		name:SetText(nameValue)
		name:GetScript("OnEnterPressed")(name)
		SelectPreset(L.SETTINGS_NAME_FORMAT_HEADER, "nickname")
		SelectPreset(L.SETTINGS_INFO_FORMAT_HEADER, "custom")
		CheckVisibility(false, true)
		local info = FindRow(L.SETTINGS_INFO_FORMAT_TOOLTIP).Input
		info:SetText(infoValue)
		info:GetScript("OnEnterPressed")(info)
		SelectPreset(L.SETTINGS_INFO_FORMAT_HEADER, "default")
		CheckVisibility(false, false)
		SelectPreset(L.SETTINGS_NAME_FORMAT_HEADER, "custom")
		SelectPreset(L.SETTINGS_INFO_FORMAT_HEADER, "custom")
		CheckVisibility(true, true)
		local nameColor = FindRow(L.SETTINGS_FORMAT_FIELD_COLOR, false, "SETTINGS_NAME_FORMAT_HEADER")
		local infoColor = FindRow(L.SETTINGS_FORMAT_FIELD_COLOR, false, "SETTINGS_INFO_FORMAT_HEADER")
		assert(nameColor.colorButton:GetText() == L.MENU_CHANGE_COLOR and nameColor.colorButton:IsEnabled(),
			"Automatic color must offer a clearly labeled color picker")
		assert(not nameColor.resetButton:IsShown() and not infoColor.resetButton:IsShown(),
			"Reset should only be visible after a custom color is selected")
		local showPicker, changeColor, cancelColor = BFL.ShowColorPicker
		BFL.ShowColorPicker = function(r, g, b, _, apply, cancel)
			changeColor, cancelColor = apply, cancel
			apply(r, g, b)
		end
		nameColor.colorButton:Click()
		changeColor(1, 1, 1)
		assert(not db:Get("friendFormatColors").name and not nameColor.resetButton:IsEnabled(),
			"Opening and confirming the picker without edits saved a color")
		changeColor(1, 0.5, 0)
		assert(infoColor.currentColor.g == 0.5 and nameColor.resetButton:IsShown() and nameColor.resetButton:IsEnabled(),
			"An actual color change did not update both swatches")
		changeColor(1, 1, 1)
		assert(db:Get("friendFormatColors").name.g == 1, "An explicit white color was ignored")
		cancelColor()
		assert(not db:Get("friendFormatColors").name, "Cancel did not restore automatic color")
		nameColor.colorButton:Click()
		changeColor(1, 0.5, 0)
		db:Get("friendFormatColors").zone = { r = 0, g = 1, b = 0 }
		infoColor.resetButton:Click()
		assert(not db:Get("friendFormatColors").name and db:Get("friendFormatColors").zone.g == 1
			and not nameColor.resetButton:IsShown(), "Reset did not restore only the selected field")
		BFL.ShowColorPicker = showPicker
		OpenFormatSearch("SETTINGS_NAME_FORMAT_TOOLTIP", L.SETTINGS_NAME_FORMAT_TOOLTIP)
		OpenFormatSearch("SETTINGS_INFO_FORMAT_TOOLTIP", L.SETTINGS_INFO_FORMAT_TOOLTIP)
		assert(db:Get("nameFormatCustom") == nameValue and FindRow(L.SETTINGS_NAME_FORMAT_TOOLTIP).Input:GetText() == nameValue,
			"Changing presets lost the saved name format")
		assert(db:Get("infoFormatCustom") == infoValue and FindRow(L.SETTINGS_INFO_FORMAT_TOOLTIP).Input:GetText() == infoValue,
			"Changing presets lost the saved info format")
		SelectPreset(L.SETTINGS_NAME_FORMAT_HEADER, "nickname")
		SelectPreset(L.SETTINGS_INFO_FORMAT_HEADER, "default")
		CheckVisibility(false, false)
		review:Navigate("rows", { key = "SETTINGS_NAME_FORMAT_HEADER" })
		Advance()
	elseif feedbackScene == "format" then
		local function CheckSearchSkin()
			assert(review.search.BFL_DarkBackdrop and review.search.BFL_DarkBackdrop:IsShown()
				and review.search.Left:GetAlpha() == 0, "Settings search is missing its theme")
		end
		CheckSearchSkin()
		for _, theme in ipairs({ "blizzard", "dark", "custom" }) do
			themes:SetTheme(theme, "search-skin-fixture")
			if theme == "blizzard" then
				assert(not review.search.BFL_DarkBackdrop:IsShown() and review.search.Left:GetAlpha() > 0,
					"The native search artwork was not restored")
			else
				CheckSearchSkin()
			end
		end
		frame:Hide()
		settingsUI:ShowLegacy()
		if narrow then
			frame:SetSize(760, 620)
			review:Layout()
		end
		Advance()
		CheckSearchSkin()
		review.search:SetFocus()
		review.search:SetText("tags")
		Advance()
		CheckSearchSkin()
		review.search.clearButton:Click()
		Advance()
		assert(review.search:GetText() == "", "The skinned search cannot clear its text")
		CheckSearchSkin()
		review:Navigate("rows")
		Advance()
		CheckSearchSkin()
		local lists = 0
		for _, row in ipairs(review.controlRows) do
			if row.GetText and row:GetText() and row:GetText():find(BFL.L.SETTINGS_FORMAT_FIELDS, 1, true) then
				assert(row:GetText():find("%%name%%") or row:GetText():find("%%level%%"), "The format list has no tokens")
				lists = lists + 1
			end
		end
		assert(lists == 0, "Format fields still clutter the settings rows")
		local nameRow = FindRow(BFL.L.SETTINGS_NAME_FORMAT_TOOLTIP)
		local infoRow = FindRow(BFL.L.SETTINGS_INFO_FORMAT_TOOLTIP)
		local function ShowFields(row)
			if review.pinnedGuideID then review:ToggleSettingHelpPin(review.guideRow, 1) end
			review:ShowSettingHelp(row, 1)
			review:ToggleSettingHelpPin(row, 1)
			assert(review.formatFieldsPanel and review.formatFieldsPanel:IsVisible(), "Format fields are missing from Setting details")
		end
		ShowFields(nameRow)
		local panel = review.formatFieldsPanel
		assert(review.formatFieldsExpanded ~= true and not panel.rows[1]:IsShown(), "Format fields must start collapsed")
		panel.header:GetScript("OnClick")(panel.header)
		assert(panel.rows[1].token:GetText() == "%name%", "Name fields use the wrong reference")
		local height = panel:GetHeight()
		panel.header:GetScript("OnClick")(panel.header)
		assert(panel:GetHeight() < height and not panel.rows[1]:IsShown(), "The reference list did not collapse")
		ShowFields(infoRow)
		assert(review.formatFieldsExpanded == false and not panel.rows[1]:IsShown(), "Changing format fields forgot the collapsed state")
		panel.header:GetScript("OnClick")(panel.header)
		local nameBefore, infoBefore = db:Get("nameFormatCustom"), db:Get("infoFormatCustom")
		local tokens = {}
		for _, item in ipairs(panel.rows) do
			if item:IsShown() then
				local box, token = item.token, item.token:GetText()
				tokens[token] = true
				box:SetFocus()
				box:GetScript("OnMouseUp")(box)
				box:SetText("Attempted edit")
				A_Admin.AdvanceTime(0.016)
				assert(box:GetText() == token, "Copy token changed: expected " .. token .. ", got " .. box:GetText())
				box:ClearFocus()
			end
		end
		assert(tokens["%accounts%"] and tokens["%games%"], "Info reference is missing its extra fields")
		assert(db:Get("nameFormatCustom") == nameBefore and db:Get("infoFormatCustom") == infoBefore,
			"Copying a reference token changed a saved format")
		if narrow then ShowFields(nameRow) end
		ShowFields(narrow and infoRow or nameRow)
		review:Focus(narrow and infoRow or nameRow, narrow and infoRow or nameRow)
		Advance()
		if narrow then
			local _, _, _, _, rowY = panel.rows[1]:GetPoint(1)
			local first = panel.top - rowY
			local offset = review.hoverHelp.scroll:GetVerticalScroll()
			assert(first >= offset - 1 and first + panel.rows[1]:GetHeight() <= offset + review.hoverHelp.scroll:GetHeight() + 1,
				"The narrow details hide the first copy field below the fold")
		end
		panel.header:GetScript("OnClick")(panel.header)
		assert(not panel.rows[1]:IsShown() and not panel.hint:IsShown(), "Collapsing leaves reference content visible")
	elseif feedbackScene == "help" then
		review:Navigate("help")
		Advance()
		assert(not review.sectionRows.SETTINGS_BETA_FEATURES_TITLE and not review.sectionRows.SETTINGS_LEGACY_DIAGNOSTICS,
			"Help still contains Beta or Diagnostics")
		review:Navigate("advanced")
		Advance()
		assert(review.sectionRows.SETTINGS_BETA_FEATURES_TITLE:IsVisible()
			and review.sectionRows.SETTINGS_LEGACY_DIAGNOSTICS:IsVisible(), "Advanced lost the moved controls")
		review:Navigate("help")
		Advance()
	elseif feedbackScene == "filters" then
		review:Navigate("filters")
		Advance()
		local registry = BFL:GetModule("FilterSortRegistry")
		local function FindFilterRow(id)
			for _, row in ipairs(review.controlRows) do
				if row.BFL_SettingIdentity == "filter/" .. id then return row end
			end
			error("Missing built-in filter " .. id)
		end
		for _, id in ipairs({ "all", "online", "offline", "wowonline", "wow", "bnet", "hideafk", "retail", "forever", "ingame", "invitable" }) do
			local entry = registry:ResolveQuickFilter(id, false)
			local row = FindFilterRow(id)
			assert(entry.description and row.BFL_SettingGuide[2][2]:find(entry.description, 1, true),
				"A built-in filter has no purpose in Setting details: " .. id)
			assert(not row.BFL_DarkBackdrop or not row.BFL_DarkBackdrop:IsShown(), "QuickFilter rows still have button borders")
		end
		FindFilterRow("wow"):Click()
		Advance()
		local panel = settingsUI.filterSortInlineEditorFrame
		assert(not panel:IsShown(), "Read-only built-ins still open an unnecessary editor panel")
		local row = FindFilterRow("wow")
		review:ShowSettingHelp(row, 2)
		review:ToggleSettingHelpPin(row, 2)
		assert(review.pinnedGuideID and review.guideEntry[2]:find(registry:ResolveQuickFilter("wow", false).description, 1, true),
			"The filter purpose did not pin in Setting details")
		Advance()
		if smartScene then
			review:ToggleSettingHelpPin(row, 2)
			local saved = registry:EnsureDB()
			settingsUI:ShowFilterSortCreateDialog("filter", "qf:available")
			Advance()
			local function Click(label)
				local control = assert(FindRow(label))
				control.BFL_SettingSlotRects[1]:Click()
				Advance()
			end
			Click(BFL.L.QF_MENU)
			Click(BFL.L.QF_SMART_SHOW)
			local draft = assert(settingsUI:GetQuickFilterDraft())
			assert(draft.smartGroup and not draft.visible and not next(saved.customQuickFilters), "Draft modified live groups")
			assert(FindButton(panel, BFL.L.FILTER_BUILDER_CREATE)):Click()
			Advance()
			local id, stored = next(saved.customQuickFilters)
			assert(stored and stored.smartGroup and not registry:IsQuickFilterVisible(id), "Missing independent Smart Group")
			local linked = FindFilterRow(id)
			assert(linked.bflSmartGroup and linked.bflSmartGroup:IsVisible(), "Missing linked filter status")
			local function AssertInView(region)
				local offset = review.content:GetTop() - region:GetTop() - review.scroll:GetVerticalScroll()
				assert(offset >= -1 and offset + region:GetHeight() <= review.scroll:GetHeight() + 1,
					"Saved QuickFilter or Smart Group confirmation is outside the viewport")
			end
			AssertInView(linked)
			if smartScene == "smart_group_confirm" then
				linked.bflDelete:Click()
				Advance()
				assert(saved.customQuickFilters[id] == stored, "Deleted a Smart Group without confirming")
				AssertInView(linked)
				AssertInView(assert(linked.bflDeleteWarning))
			elseif smartScene ~= "smart_group_manage" then
				assert(settingsUI:OpenSmartGroupFilter(id), "Cannot reopen hidden filter from group")
				Advance()
				local smart = FindRow(BFL.L.QF_SMART_SHOW)
				assert(smart.BFL_SettingSlotRects[1]:GetChecked(), "Missing Smart Group selection after apply")
				review:ShowSettingHelp(smart, 1)
				assert(review.guideEntry[2]:find(BFL.L.QF_SMART_HELP, 1, true), "Smart Group guide is missing")
				Advance()
			end
		elseif quickFilterScene then
			review:ToggleSettingHelpPin(row, 2)
			local saved = registry:EnsureDB()
			local nextID, active = saved.nextCustomQuickFilterId, saved.quickFilter
			local order = table.concat(saved.quickFilterOrder, ",")
			assert(not next(saved.customQuickFilters), "QuickFilter fixture requires a clean profile")
			settingsUI:ShowFilterSortCreateDialog("filter", "qf:available")
			Advance()
			local draft = assert(settingsUI:GetQuickFilterDraft(), "The availability template did not open a draft")
			if quickFilterScene == "quickfilter_advanced" then
				local mode
				for _, control in ipairs(panel.components) do
					if control.BFL_SearchLabels and control.BFL_SearchLabels[1] == BFL.L.SETTINGS_TAB_ADVANCED then
						mode = control.BFL_SettingSlotRects[1]
					end
				end
				assert(mode, "Missing advanced control")
				mode:Click()
				Advance()
				assert(settingsUI:GetFilterSortTabHost().bflQuickSession.advanced, "Advanced controls did not open")
			end
			assert(draft.ast and not draft.invalid and review.route == "filters", "Invalid QuickFilter draft")
			assert(review.filterSampleLabel:IsVisible() and review.filterSampleLabel:GetText():find(BFL.L.QF_DRAFT, 1, true),
				"The preview did not identify the unsaved draft")
			-- PreviewMode supplies fictional friends and must never produce a live count.
			assert(registry:CountQuickFilterDraft(draft.ast) == nil, "Mock friends contributed to the live count")
			assert(review.filterMatches:IsVisible() and review.filterExcluded:IsVisible(), "Missing sample selectors")
			local function CheckSample(excluded)
				local widget = review.sampleWidgets[1]
				assert(widget and widget:IsVisible(), "The draft preview has no visible sample")
				local friend = widget.BFL_SettingsSampleData.friend
				assert(friend.settingsSample and registry:EvaluateSettingsFilterAST(draft.ast, friend) == not excluded,
					"The displayed sample does not belong to the selected result set")
			end
			CheckSample(false)
			if quickFilterScene == "quickfilter_excluded" then
				review.filterExcluded:Click()
				Advance()
				assert(review.filterShowExcluded and review.previewNote:IsVisible()
					and review.previewNote:GetText():find(BFL.L.QF_UNMET .. " · ", 1, true),
					"The excluded sample has no explanation")
				CheckSample(true)
			end
			assert(not next(saved.customQuickFilters) and saved.nextCustomQuickFilterId == nextID
				and saved.quickFilter == active and table.concat(saved.quickFilterOrder, ",") == order,
				"Previewing a draft created or applied a filter")
		end
	elseif feedbackScene == "performance" then
		review:Navigate("automatic")
		Advance()
		local engine = BFL:GetModule("SkinEngine")
		local skinTree, scans = engine.SkinTree, 0
		engine.SkinTree = function(owner, target, ...)
			if target == frame then scans = scans + 1 end
			return skinTree(owner, target, ...)
		end
		for _, route in ipairs({ "rows", "automatic", "layout", "tags", "theme", "filters", "raid", "rows", "automatic" }) do
			review:Navigate(route)
			for _, row in ipairs(review.controlRows) do
				for _, field in ipairs({ "Input", "DropDown", "RightDropdown", "Slider", "checkBox", "LeftCheckbox", "RightCheckbox" }) do
					local control = row[field]
					if control and control:IsVisible() then
						assert(engine:IsMSUFControl(control) or control.BFL_DarkBackdrop and control.BFL_DarkBackdrop:IsShown(),
							"Unstyled " .. field .. " before the first frame on " .. route)
					end
				end
			end
			Advance()
			if route == "raid" then
				assert(review.sectionRows.SETTINGS_RAID_SHORTCUTS_TITLE:IsVisible(), "Raid Shortcuts are hidden")
			end
		end
		review:Navigate("filters")
		Advance()
		for _ = 1, 3 do
			local visibility
			for _, row in ipairs(review.controlRows) do
				if row.BFL_SettingIdentity and row.BFL_SettingIdentity:match("^filter/") then
					visibility = row.BFL_SettingSlotRects[1]
					break
				end
			end
			assert(visibility, "The QuickFilter visibility checkbox is missing")
			visibility:Click()
			Advance()
		end
		settingsUI:OnSimpleModeChanged(true)
		Advance()
		settingsUI:OnSimpleModeChanged(false)
		Advance()
		engine.SkinTree = skinTree
		assert(scans == 0, "Navigation or Simple Mode rescanned the complete Settings tree " .. scans .. " times")
	elseif feedbackScene == "window-fonts" then
		review:Navigate("windowFonts")
		Advance()
		assert(review.sectionRows.SETTINGS_WINDOW_TITLE_FONT:IsVisible(), "Window title fonts are unreachable")
		assert(review.sectionRows.SETTINGS_ACTION_BUTTON_FONT:IsVisible(), "Action button fonts are unreachable")
		local title = frame.TitleContainer.TitleText
		local originalPath, originalSize = title:GetFont()
		db:Set("fontWindowTitle", "Arial Narrow")
		db:Set("fontSizeWindowTitle", 18)
		db:Set("fontSizeActionButton", 16)
		BFL.FontManager:RefreshWindowFonts()
		local selectedPath, size = title:GetFont()
		assert(size == 18, "Changing the title font did not update the open Settings window")
		assert(selectedPath:lower():find("arialn", 1, true), "The selected title font face did not apply")
		BFL.FontManager:ResetWindowFont("WindowTitle")
		local resetPath, resetSize = title:GetFont()
		assert(resetSize == originalSize and resetPath == originalPath, "Reset did not restore the native title font")
		assert(db:Get("fontSizeActionButton") == 16, "Resetting titles changed the action-button setting")
		db:Set("fontSizeWindowTitle", 18)
		BFL.FontManager:RefreshWindowFonts()
		settingsUI:RefreshFontsTab()
		for _, row in ipairs(review.controlRows) do
			local entry = row.BFL_SettingGuide and row.BFL_SettingGuide[1]
			if entry and entry[4] and entry[4][1] == "fontSizeWindowTitle" then
				review:ShowSettingHelp(row, 1)
				review:ToggleSettingHelpPin(row, 1)
				assert(review.pinnedGuideID, "Window font help did not pin")
				local _, _, _, current = review:GetComparison()
				assert(current == 18, "The font preview does not represent the selected size")
				break
			end
		end
		assert(review.guideEntry and review.guideEntry[4].windowFont, "Window fonts have no preview")
	elseif feedbackScene == "skin-footer" then
		settingsUI:HideLegacyWindow()
		settings:ApplySize(700, 700)
		frame = BetterFriendsFrame
		local friendsUI = BFL:GetModule("FriendsUI")
		for _, theme in ipairs({ "dark", "custom", "blizzard", "custom" }) do
			themes:SetTheme(theme, "footer-regression")
			Advance()
			assert(friendsUI.root.BottomFade:IsShown() == (theme == "blizzard"), "The footer gradient has the wrong theme visibility")
			assert(friendsUI.root.TopFade:IsShown() == (theme == "blizzard"), "The header gradient has the wrong theme visibility")
		end
	elseif feedbackScene == "input-layer" then
		local editor = BFL:GetWindow("FriendTagEditor")
		editor:Show()
		Advance()
		frame = assert(BFL.ShowInputDialog("BFL_FRIEND_TAG_EDITOR_CREATE_SECTION"))
		local point, parent, relative, x, y = frame:GetPoint(1)
		assert(point == "TOP" and relative == "TOP" and x == 0 and y == -135,
			"The input dialog does not match Blizzard's top anchor")
		assert(frame:GetFrameStrata() == "DIALOG" and frame:GetFrameLevel() > editor.frame:GetFrameLevel(),
			"The Section input opens behind the Tag Editor")
		assert(frame.EditBox:GetFrameLevel() > frame:GetFrameLevel() and frame.button1:GetFrameLevel() > frame:GetFrameLevel(),
			"The input controls did not rise with the private dialog")
		frame:ClearAllPoints()
		frame:SetPoint("CENTER")
		frame.button2:Click()
		frame = assert(BFL.ShowInputDialog("BFL_FRIEND_TAG_EDITOR_CREATE_SECTION"))
		point, parent, relative, x, y = frame:GetPoint(1)
		assert(point == "TOP" and y == -135, "Reopening did not restore the native dialog anchor")
	elseif feedbackScene == "skin-tabs" then
		review:Navigate("filters")
		Advance()
		for index = 1, 8 do
			themes:SetTheme(index <= 4 and "dark" or "custom", "tab-regression")
			local text = index % 2 == 1 and BFL.L.FILTER_BUILDER_SORTERS or BFL.L.FILTER_BUILDER_FILTERS
			local button = assert(FindButton(review.content, text), "Missing builder tab")
			button:GetScript("OnClick")(button)
			Advance()
			button = assert(FindButton(review.content, text))
			assert(button.BFL_DarkTabButton and BFL:GetModule("SkinEngine"):IsTabSelected(button),
				"Anonymous tab state: themed=" .. tostring(button.BFL_DarkTabButton) .. " activeArt=" .. tostring(button.LeftActive and button.LeftActive:IsShown())
				.. " id=" .. tostring(button:GetID()) .. " parentSelection=" .. tostring(button:GetParent().selectedTab))
			for _, key in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive", "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
				assert(not button[key] or button[key]:GetAlpha() == 0, "A native tab texture bleeds through: " .. key)
			end
			local anchor, _, _, _, textY = button.Text:GetPoint(1)
			assert(anchor == "CENTER" and textY == 0, "Tab text is not centered in its themed surface")
		end
		themes:SetTheme("blizzard", "tab-native-restoration")
		Advance()
		assert(FindButton(review.content, BFL.L.FILTER_BUILDER_FILTERS).LeftActive:GetAlpha() > 0, "Restoring Blizzard lost native tab art")
		themes:SetTheme("custom", "tab-final")
		Advance()
	elseif feedbackScene == "skin-hover" then
		review:Navigate("layout")
		Advance()
		review.scroll:SetVerticalScroll(math.max(0, review.scroll.BFL_SettingsContentHeight - review.scroll:GetHeight()))
		local button = assert(FindButton(review.content, RESET), "Missing window reset action")
		local enter = button:GetScript("OnEnter")
		if enter then enter(button) end
		button:LockHighlight()
		BFL:GetModule("SkinEngine"):ApplyButtonState(button, "hover")
		assert(not button:GetHighlightTexture() or button:GetHighlightTexture():GetAlpha() == 0, "Button hover exposes native artwork")
		local scrollRow = FindRow(BFL.L.SETTINGS_WINDOW_SMOOTH_SCROLLING)
		assert(scrollRow:GetTop() > button:GetTop(), "The Reset action is still above Smooth Scrolling")
	elseif feedbackScene == "scrollbars" then
		review:Navigate("rows")
		Advance()
		review.scroll:SetVerticalScroll(0)
		Advance()
		assert(not review.scroll.ScrollBar.Back:IsEnabled() and review.scroll.ScrollBar.Forward:IsEnabled(),
			"The scrollbar fixture needs a disabled Back and an enabled Forward button")
		local bar = review.scroll.ScrollBar
		local function CheckAccent(expected)
			local r, g, b = BFL:GetThemeAccentColor()
			assert(math.abs(r-expected[1]) < 0.001 and math.abs(g-expected[2]) < 0.001 and math.abs(b-expected[3]) < 0.001,
				string.format("Expected custom accent %.2f/%.2f/%.2f, got %.2f/%.2f/%.2f (theme %s)",
					expected[1], expected[2], expected[3], r, g, b, BFL:GetEffectiveTheme()))
		end
		local function CheckColors()
			local r, g, b = BFL:GetThemeAccentColor()
			for _, widget in ipairs({ bar:GetThumb(), bar.Back, bar.Forward }) do
				local texture = widget.Texture or widget.Middle
				local tr, tg, tb = texture:GetVertexColor()
				if widget:IsEnabled() then
					assert(math.abs(tr-r) < 0.001 and math.abs(tg-g) < 0.001 and math.abs(tb-b) < 0.001,
						"An active native scrollbar part lost its accent")
				else
					assert(tr == 1 and tg == 1 and tb == 1 and texture:IsDesaturated(),
						"A disabled native arrow retained an accent tint")
				end
				assert(not widget.BFL_DarkBackdrop or not widget.BFL_DarkBackdrop:IsShown(), "A native scrollbar part was rebuilt")
			end
			assert(bar:GetWidth() == 8 and not bar.BFL_DarkScrollBarSkinned, "The native scrollbar geometry was replaced")
		end
		CheckColors()
		CheckAccent({ 0.1, 0.8, 0.65 })
		bar:SetScrollPercentage(0.5)
		Advance()
		CheckColors()
		assert(bar.Back:IsEnabled() and bar.Forward:IsEnabled(), "Both middle-position arrows must be usable")
		bar.Forward:OnEnter(); bar.Forward:OnMouseDown(); bar.Forward:OnMouseUp(); bar.Forward:OnLeave()
		CheckColors()
		bar:SetScrollPercentage(1)
		Advance()
		CheckColors()
		assert(not bar.Forward:IsEnabled(), "Forward must disable at the bottom")
		themes:SetTheme("blizzard", "scrollbar-restoration")
		local r, g, b = bar:GetThumb().Middle:GetVertexColor()
		assert(r == 1 and g == 1 and b == 1 and not bar:GetThumb().Middle:IsDesaturated(), "Blizzard scrollbar colors were not restored")
		themes:SetTheme("dark", "scrollbar-restoration")
		CheckColors()
		themes:SetTheme("custom", "scrollbar-restoration")
		CheckColors()
		db:Set("customTheme", { accentColor = { r = 0.8, g = 0.2, b = 0.6, a = 1 } })
		themes:ApplyCurrentTheme("custom-theme-color")
		CheckColors()
		CheckAccent({ 0.8, 0.2, 0.6 })
		db:Set("customTheme", { accentColor = { r = 0.1, g = 0.8, b = 0.65, a = 1 } })
		themes:ApplyCurrentTheme("custom-theme-color")
		bar:SetScrollPercentage(0)
		Advance()
		CheckColors()
		CheckAccent({ 0.1, 0.8, 0.65 })
	elseif feedbackScene == "scroll" then
		review:Navigate("layout")
		Advance()
		local row = FindRow(BFL.L.SETTINGS_WINDOW_SMOOTH_SCROLLING)
		assert(db:Get("enableSettingsSmoothScrolling") == false, "Settings scrolling is not opt-in")
		local friendScrolling = db:Get("enableSmoothScrolling")
		row.checkBox:SetChecked(true)
		row.checkBox:GetScript("OnClick")(row.checkBox)
		assert(db:Get("enableSettingsSmoothScrolling") == true, "The Settings checkbox did not enable smooth scrolling")
		assert(db:Get("enableSmoothScrolling") == friendScrolling, "The Settings option changed friends list scrolling")
		review:Navigate("rows")
		Advance()
		local scroll = review.scroll
		scroll:SetVerticalScroll(0)
		scroll:GetScript("OnMouseWheel")(scroll, -1)
		A_Admin.AdvanceTime(0.016)
		assert(scroll:GetVerticalScroll() > 0 and scroll:GetVerticalScroll() < 30, "Settings did not animate wheel input")
		scroll:GetScript("OnMouseWheel")(scroll, -1)
		Advance()
		assert(math.abs(scroll:GetVerticalScroll() - 60) < 0.1, "Fast wheel input lost scroll distance")
		scroll:GetScript("OnMouseWheel")(scroll, -1)
		review:Navigate("layout")
		Advance()
		assert(scroll:GetVerticalScroll() == 0, "A category change resumed the old scroll animation")
		row = FindRow(BFL.L.SETTINGS_WINDOW_SMOOTH_SCROLLING)
		row.checkBox:SetChecked(false)
		row.checkBox:GetScript("OnClick")(row.checkBox)
		assert(db:Get("enableSettingsSmoothScrolling") == false, "The Settings checkbox did not disable smooth scrolling")
		row.checkBox:SetChecked(true)
		row.checkBox:GetScript("OnClick")(row.checkBox)
		review.scroll:SetVerticalScroll(math.max(0, review.scroll.BFL_SettingsContentHeight - review.scroll:GetHeight()))
		review:ShowSettingHelp(row, 1)
		review:ToggleSettingHelpPin(row, 1)
		assert(review.pinnedGuideID and not review.guideEntry.showComparison, "Scrolling help did not pin as an explanation")
		assert(not review.favoriteHighlight or not review.favoriteHighlight:IsShown(), "Settings scrolling highlights an unrelated friend")
	elseif feedbackScene == "scale" then
		review:Navigate("layout")
		Advance()
		local preferredWidth, preferredHeight = narrow and 760 or 1170, narrow and 620 or 800
		local function ChangeScale(value)
			local input = FindRow(BFL.L.SETTINGS_FRAME_SCALE).Input
			input:SetText(tostring(value))
			input:GetScript("OnEnterPressed")(input)
			Advance()
			assert(db:Get("windowScale") == value, "The scale input did not apply its value")
			local x, y, width, height = BFL.WindowGeometry:GetRect(frame)
			assert(x >= -0.01 and y >= -0.01 and x + width <= UIParent:GetWidth() + 0.01
				and y + height <= UIParent:GetHeight() + 0.01, "Live scaling leaves Settings outside the screen")
			local saved = db:Get("settingsWindowSize")
			assert(saved.width == preferredWidth and saved.height == preferredHeight,
				"Live scaling overwrites the preferred Settings size")
		end
		for _, value in ipairs({ 1.5, 0.75, 2, 1 }) do ChangeScale(value) end
		assert(math.abs(frame:GetWidth() - preferredWidth) < 1 and math.abs(frame:GetHeight() - preferredHeight) < 1,
			"Scaling back down does not restore the preferred Settings size")
		ChangeScale(1.5)
	elseif feedbackScene == "resize" then
		local frameSettings = BFL:GetModule("FrameSettings")
		local grip = frame.BFL_ResizeGrip
		assert(grip and grip:IsVisible(), "Settings has no resize grip")
		grip:GetScript("OnMouseDown")(grip, "LeftButton")
		frame:SetSize(760, 620)
		grip:GetScript("OnMouseUp")(grip, "LeftButton")
		local saved = db:Get("settingsWindowSize")
		assert(saved.width == 760 and saved.height == 620, "Resizing did not persist the chosen dimensions")
		settingsUI:Hide()
		settingsUI:ShowLegacy()
		assert(math.abs(frame:GetWidth() - 760) < 1 and math.abs(frame:GetHeight() - 620) < 1,
			"Settings forgot its size when reopened")
		frameSettings:ResetSettingsWindowSize()
		assert(frame:GetWidth() > 760, "Reset did not restore the default Settings width")
		db:Set("settingsWindowSize", saved)
		frameSettings:FitSettingsWindow(frame)
		review:Navigate("windowFonts")
	elseif feedbackScene == "docking" then
		local geometry = BFL.WindowGeometry
		local owner = BetterFriendsFrame
		local function Move(x)
			geometry:SetTopLeft(owner, x, UIParent:GetHeight() - 8)
			Advance()
		end
		Move(UIParent:GetWidth() - owner:GetWidth() - 40)
		local ownerX = geometry:GetRect(owner)
		local settingsX = geometry:GetRect(frame)
		assert(settingsX < ownerX, "Settings did not dock on the available left side")
		Move(10)
		ownerX = geometry:GetRect(owner)
		settingsX = geometry:GetRect(frame)
		assert(settingsX > ownerX, "Settings remained stuck at the screen edge")
		local fs = BFL:GetModule("FrameSettings")
		db:Set("useUIPanelSystem", false)
		fs:SavePosition()
		local x, y = geometry:GetRect(owner)
		geometry:SetTopLeft(owner, 400, 600)
		fs:ApplyPosition()
		local newX, newY = geometry:GetRect(owner)
		assert(math.abs(x - newX) < 1 and math.abs(y - newY) < 1, "Reopening changed the effective saved position")
		HideBetterFriendsFrame()
		Advance()
		geometry:SetTopLeft(owner, 400, 600)
		ShowBetterFriendsFrame()
		Advance()
		newX, newY = geometry:GetRect(owner)
		assert(math.abs(x - newX) < 1 and math.abs(y - newY) < 1, "The normal close/open path lost the saved position")
		if frame.BFL_SettingsAnchorButton then
			local button = frame.BFL_SettingsAnchorButton
			local strata = frame:GetFrameStrata()
			button:Click()
			assert(db:Get("settingsWindowDetached") and frame:GetParent() == UIParent, "Settings did not detach from the friends list")
			assert(frame:GetFrameStrata() == strata, "Detaching changed Settings frame strata")
			local handle = frame.BFL_SettingsDragHandle
			assert(handle:IsVisible(), "Detached Settings cannot be dragged by the title bar")
			handle:GetScript("OnDragStart")(handle)
			geometry:SetTopLeft(frame, 70, UIParent:GetHeight() - 50)
			handle:GetScript("OnDragStop")(handle)
			local saved = db:Get("settingsWindowPosition")
			assert(saved and math.abs(saved.x - 70) < 1, "Dragging Settings did not save its position")
			Move(UIParent:GetWidth() - owner:GetWidth() - 40)
			assert(math.abs(geometry:GetRect(frame) - saved.x) < 1, "Moving BFL moved the detached Settings window")
			HideBetterFriendsFrame()
			Advance()
			assert(frame:IsVisible(), "Detached Settings closed with the friends list")
			settingsUI:HideLegacyWindow()
			geometry:SetTopLeft(frame, 200, 500)
			settingsUI:ShowLegacy()
			Advance()
			local restoredX, restoredY, _, height = geometry:GetRect(frame)
			assert(not owner:IsShown() and math.abs(restoredX - saved.x) < 1 and math.abs(restoredY + height - saved.top) < 1,
				"Reopening displaced detached Settings or opened the friends list")
			button:Click()
			Advance()
			assert(not db:Get("settingsWindowDetached") and owner:IsShown() and frame:GetParent() == owner,
				"The anchor button did not reattach Settings")
			assert(frame:GetFrameStrata() == strata, "Reattaching changed Settings frame strata")
		end
	elseif feedbackScene == "input" then
		local dialogs = BFL:GetModule("Dialogs")
		local editor = BFL:GetWindow("FriendTagEditor")
		if withFrameColor then
			C_AddOns.EnableAddOn("FrameColor")
			local loaded, reason = C_AddOns.LoadAddOn("FrameColor")
			assert(loaded, "FrameColor could not load: " .. tostring(reason))
			FrameColor:EnableSkin("_PopUpDialogs")
		end
		db:Set("useThemedDialogs", true)
		editor:Show()
		editor.frame.createSection:Click()
		local input = assert(dialogs.inputDialog)
		assert(input.which == "BFL_FRIEND_TAG_EDITOR_CREATE_SECTION", "Create Section did not use the private input dialog")
		input.button2:Click()
		input = assert(BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP"))
		assert(input:GetName() == "BFLInputDialog" and input.BFL_DarkSkin, "Group input did not receive the BFL theme")
		assert(not input.EditBox:IsNumeric(), "The private group input blocks letters")
		input.EditBox:SetText("")
		assert(not input.button1:IsEnabled(), "An invalid group name is accepted")
		input.EditBox:SetText("Raid Friends")
		Advance()
		assert(input.button1:IsEnabled(), "A valid group name is rejected: " .. tostring(input.BFL_ErrorLabel:GetText())
			.. "; validator=" .. tostring(input.BFL_GroupEditBoxColor) .. "; spec=" .. tostring(input.which))
		input.button2:Click()
		local list = BFL:GetModule("FriendsList")
		local createGroup, renameGroup = list.CreateGroup, list.RenameGroup
		local acceptedName, acceptedFriend, renamedID
		list.CreateGroup = function(_, name, friend) acceptedName, acceptedFriend = name, friend; return "qa" end
		list.RenameGroup = function(_, id, name) renamedID, acceptedName = id, name; return true end
		input = BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP_AND_ADD_FRIEND", nil, nil, "qa-friend")
		input.EditBox:SetText("QA Group")
		Advance()
		input.EditBox:GetScript("OnEnterPressed")(input.EditBox)
		Advance()
		assert(acceptedName == "QA Group" and acceptedFriend == "qa-friend" and not input:IsShown(),
			"Enter did not preserve the group/friend context")
		input = BFL.ShowInputDialog("BETTER_FRIENDLIST_RENAME_GROUP", nil, nil, "favorites")
		input.EditBox:SetText("QA Renamed")
		Advance()
		input.button1:Click()
		Advance()
		assert(renamedID == "favorites" and acceptedName == "QA Renamed" and not input:IsShown(),
			"Rename did not preserve the selected group")
		list.CreateGroup, list.RenameGroup = createGroup, renameGroup
		db:Set("useThemedDialogs", false)
		local native = assert(BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP"))
		assert(native ~= input and not native.BFL_DarkSkin, "The native popup received a BFL skin")
		native.EditBox:SetNumeric(true)
		native:Hide()
		native = assert(BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP"))
		assert(not native.EditBox:IsNumeric(), "The native fallback lost the numeric-input reset")
		native:Hide()
		local other = assert(StaticPopup_Show("SET_FRIENDNOTE", "Sample Friend", nil, "sample"))
		assert(not other.BFL_DarkSkin, "Another Blizzard dialog inherited the BFL popup skin")
		other:Hide()
		db:Set("useThemedDialogs", true)
		editor.frame:Hide()
		frame = assert(BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP"))
		frame.EditBox:SetText("Raid Friends")
	elseif feedbackScene == "popup" then
		if withFrameColor then
			assert(C_AddOns.DoesAddOnExist("FrameColor"), "FrameColor was not discovered in the isolated addon directory")
			C_AddOns.EnableAddOn("FrameColor")
			local loaded, reason = C_AddOns.LoadAddOn("FrameColor")
			assert(loaded, "FrameColor could not load in the fixture " .. tostring(reason))
			FrameColor:EnableSkin("_PopUpDialogs")
		end
		local popup = assert(StaticPopup_Show("BETTER_FRIENDLIST_CREATE_GROUP"))
		popup.EditBox:SetNumeric(true)
		popup:Hide()
		popup = assert(StaticPopup_Show("BETTER_FRIENDLIST_CREATE_GROUP"))
		assert(not popup.EditBox:IsNumeric(), "A reused numeric popup blocks group-name letters")
		popup.EditBox:SetText("Raid Friends")
		assert(popup.EditBox:GetText() == "Raid Friends", "The group dialog did not retain a text name")
		frame = popup
	end
	Advance()
end

if sideTabPosition and sideTabPosition ~= "" then
	local friendsUI = assert(BFL:GetModule("FriendsUI"))
	local function AdvanceTabs() for _ = 1, 10 do A_Admin.AdvanceTime(0.016) end end
	if sideTabTheme and sideTabTheme ~= "" then
		BFL:GetModule("ThemeManager"):SetTheme(sideTabTheme, "side-tab-fixture")
	end
	local originalSection = friendsUI.selectedSection
	for _, side in ipairs({ "left", "right", "left", sideTabPosition }) do
		friendsUI:SetSideTabPosition(side)
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -32)
		AdvanceTabs()
		assert(friendsUI:GetSideTabPosition() == side, "The tab side was not saved")
		assert(friendsUI.selectedSection == originalSection, "Changing tab side changed the selected section")
		for _, tab in ipairs(friendsUI.sideTabs) do
			if tab:IsVisible() then
				local themedLayer = tab.BFL_ThemedIconLayer
				local icon = themedLayer and themedLayer:IsShown() and themedLayer.Icon or tab.Icon
				local layer, sublevel = icon:GetDrawLayer()
				assert(icon:IsShown() and icon:GetAlpha() > 0 and layer == "OVERLAY" and sublevel >= 4,
					"The tab icon is hidden or behind the mirrored tab artwork")
				local point, _, relativePoint = tab:GetPoint()
				assert(point == (side == "left" and "TOPRIGHT" or "TOPLEFT"), "The tab rail uses the wrong side")
				local x = select(4, icon:GetPoint())
				if sideTabTheme ~= "dark" and sideTabTheme ~= "custom" then
					assert(side == "left" and x > 0 or side == "right" and x < 0, "The icon did not follow the mirrored shell")
				end
				if tab.Mask then
					assert(tab.Mask:GetAtlas() == "common-sidetab-mask", "The native icon mask was converted into mirrored chrome")
				end
				for _, key in ipairs({ "Background", "SelectedTexture", "HighlightTexture", "TabGlow" }) do
					local texture = tab[key]
					local state = texture and texture.BFL_SideTabCoordinates
					if state then
						if side == "left" then
							local ulX = texture:GetTexCoord()
							assert(ulX == state.normal[5], "The tab artwork has stale texture coordinates")
						else
							assert(texture:GetAtlas() == state.atlas, "The original tab atlas was not restored")
						end
					end
				end
			end
		end
	end
	if showFriendTabSettings then
		UseGermanLocale()
		BFL:GetModule("Settings"):ShowLegacyReview()
		if narrow then BetterFriendlistSettingsFrame:SetSize(760, 620) end
		local review = BFL:GetModule("LegacySettingsReview")
		review:Navigate("friendTabs")
		AdvanceTabs()
		local found
		for _, row in ipairs(review.controlRows) do
			if row.BFL_Comparison and row.BFL_Comparison[1] and row.BFL_Comparison[1][1] == "modernSideTabPosition" then
				found = row
				break
			end
		end
		assert(found and found:IsVisible(), "The Tab Position setting is unreachable")
		review:ShowSettingHelp(found, 1)
		review:ToggleSettingHelpPin(found, 1)
		AdvanceTabs()
		frame = assert(BetterFriendlistSettingsFrame)
	end
end

if showSelfAndColumnFonts then
	if narrow then BFL:GetModule("ThemeManager"):SetTheme("dark", "column-font-fixture") end
	local friends, db = BFL:GetModule("FriendsList"), BFL:GetModule("DB")
	local model = BFL:GetModule("TableView")
	local note = narrow and "Meist nach dem Abendessen online. Komme gern in ein paar Dungeons mit oder helfe bei den wöchentlichen Quests. Schreib mir, wenn die Gruppe einen Heiler braucht."
		or "Usually online after dinner. Happy to run a few dungeons or help with weekly quests. Leave a message if the group needs a healer."
	for _, contact in ipairs(friends.friendsList) do
		if contact.connected then contact.note = note end
	end
	db:Set("showSelfInFriendsList", true)
	if interfaceStyle == "table" then
		db:Set("fontSizeFriendName", 18)
		db:Set("fontSizeFriendInfo", 18)
	end
	friends:UpdateFontCache()
	if BFL.Compat.GetLocalCharacterDisplay then
		BFL.Compat.GetLocalCharacterDisplay = function() return "Liora", "Argent Dawn" end
	end
	GetRealZoneText = function() return narrow and "Valdrakken" or "Dornogal" end
	local unitLevel, unitClass = UnitLevel, UnitClass
	UnitLevel = function(unit) if unit == "player" then return 42 end return unitLevel(unit) end
	UnitClass = function(unit) if unit == "player" then return narrow and "Magier" or "Mage", "MAGE", 8 end return unitClass(unit) end
	if interfaceStyle == "table" then
		local layout = model:GetLayout("friends")
		for _, column in ipairs(layout.columns) do
			column.visible = column.id == "name" or column.id == "character" or column.id == "note"
				or (not showTableSettings and (column.id == "status" or column.id == "level" or column.id == "zone"))
			if column.id == "note" then
				column.width, column.wrap, column.fontSize = 250, true, 10
			end
		end
		model:SaveLayout("friends", layout)
	else
		friends.forceLayoutRebuild = true
		friends:RenderDisplay()
	end
	for _ = 1, 16 do A_Admin.AdvanceTime(0.016) end
	local selfRow
	friends.scrollBox:ForEachFrame(function(row)
		if row.SelfLabel or row.selfRow then
			assert(not selfRow, "Only one self entry may be visible")
			selfRow = row
		end
	end)
	assert(selfRow, "The viewport lacks the self row")
	if selfRow.selfRow then
		local entry = selfRow.selfRow
		assert(not entry:IsMouseEnabled() and not selfRow:IsMouseEnabled(), "The self row or its container can receive mouse input")
		assert(not entry.friendData, "The self row exposes contact data")
		assert(not entry.travelPassButton or not entry.travelPassButton:IsShown(), "The self row exposes an invite button")
		if interfaceStyle == "table" then
			assert(entry.tableContext.character:find("Liora", 1, true) and entry.tableContext.zone ~= "", "The table lacks character details")
		else
			assert(entry.Name:GetText():find("Liora", 1, true) and entry.Info:GetText():find(GetRealZoneText(), 1, true),
				"The card lacks character details")
			assert(entry.Name:GetJustifyH() == "LEFT" and entry.Info:GetJustifyH() == "LEFT",
				"The self card must keep the normal left alignment after applying the font")
			local other
			friends.scrollBox:ForEachFrame(function(row)
				if row.friendData and row.friendData.type == "bnet" and row.friendData.connected and not other then other = row end
			end)
			assert(other and entry:GetHeight() >= other.bflControlRowHeight, "The self card uses reduced row geometry")
		end
	else
		assert(selfRow.SelfName:GetText() == "Liora", "The baseline lacks fixture identity")
	end
	if interfaceStyle == "table" and narrow then
		local viewport = assert(friends.scrollBox:GetParent())
		local host = model:Configure(viewport, "friends", friends.scrollBox, friends.scrollBar)
		local selfX, selfHeight = selfRow:GetLeft(), selfRow:GetHeight()
		host.slider:SetScrollPercentage(1)
		assert(host.offset > 0, "The narrow fixture has no horizontal range")
		assert(selfRow:GetLeft() == selfX and selfRow:GetHeight() == selfHeight, "Horizontal scrolling moved or resized the self row")
		host.slider:SetScrollPercentage(0)
	end
end

if showTableSettings then
	local model = BFL:GetModule("TableView")
	model.editorView = profileDefinition.components and profileDefinition.components.recent_allies and "recent_allies" or "friends"
	if showSelfAndColumnFonts then
		model.editorID = "note"
	else
		model:CreateColumn()
		model:Draft().title = "Details"
		model:Draft().format = "%name% - %level%"
	end
	if showSelfAndColumnFonts then
		model:OpenSettings(model.editorView, model.editorID)
	else
		BFL:GetModule("Settings"):ShowLegacyReview()
		BFL:GetModule("LegacySettingsReview"):Navigate("table")
	end
	local settingsFrame = assert(BetterFriendlistSettingsFrame)
	if narrow then settingsFrame:SetSize(760, 620) end
	if showSelfAndColumnFonts and narrow then settingsFrame:SetScale(0.92) end
	settingsFrame:ClearAllPoints()
	settingsFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 30, -30)
	for _ = 1, 10 do A_Admin.AdvanceTime(0.016) end
	local review = BFL:GetModule("LegacySettingsReview")
	if showSelfAndColumnFonts and not narrow then
		settingsFrame:SetSize(1120, 800)
		for _ = 1, 6 do A_Admin.AdvanceTime(0.016) end
		BFL:GetModule("TableSettings"):RefreshEditor()
	end
	if not showSelfAndColumnFonts or narrow then
		review.scroll:SetVerticalScroll(math.max(0, (review.controlsHeight or 0) - review.scroll:GetHeight()))
	end
	if showSelfAndColumnFonts and model.CanStyleColumn then
		local editor = BFL:GetModule("TableSettings")
		local checked = 0
		for _, column in ipairs(editor.frames) do
			if column.actionButtons and column.checkBox then
				local edge = column.checkBox:GetLeft()
				for _, action in ipairs(column.actionButtons) do
					if action:IsShown() then
						assert(action:GetRight() < edge, "Table action overlaps the visibility checkbox or another action")
						edge = action:GetLeft()
					end
				end
				assert(column.handle:GetRight() < edge, "Drag handle covers the table actions")
				checked = checked + 1
			end
		end
		assert(checked > 0, "No column controls checked")
		local reset = editor.focusRows["table.reset.widths"]
		assert(reset:GetFontString():GetUnboundedStringWidth() < reset:GetWidth(), "Reset label exceeds button width")
		assert(review.previewDetached or review.hoverHelp:GetWidth() <= 300, "Text-only help takes preview width")
		local row = assert(editor.focusRows["table.fontSize"], "Column font size control is unavailable")
		assert(model:Draft().fontSize == 10 and row.BFL_SettingHelpKey == "TABLE_COLUMN_FONT_SIZE")
		review:ShowSettingHelp(row, 1)
		review:ToggleSettingHelpPin(row, 1)
		for _ = 1, 12 do A_Admin.AdvanceTime(0.016) end
	end
	frame = UIParent
end

MarkCaptureComplete(frame)
