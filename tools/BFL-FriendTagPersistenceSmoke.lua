-- lua tools/BFL-FriendTagPersistenceSmoke.lua <repo>
-- Real editor/profile persistence in isolated fresh and migrated profiles.
local root = arg[1] or "."
local function read(path)
	local file = assert(io.open(root .. "/" .. path, "rb")); local source = file:read("*a"); file:close(); return source
end
local harness = read("tools/BFL-SettingsReliabilitySmoke.lua")
local boundary = assert(harness:find("-- Test the deployed settings paths.", 1, true))
local makeFixture = assert(load(harness:sub(1, boundary - 1) .. "\nreturn BFL, env, execute", "@isolated tag fixture", "t", _G))
local function make()
	local bfl, env, execute = makeFixture()
	function bfl:GetInteractionModule(name) return self:GetModule(name) end
	return bfl, env, execute
end
local checks = 0
local function equal(actual, expected, message)
	checks = checks + 1
	assert(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
for _, migrated in ipairs({ false, true }) do
	local BFL, env, execute = make()
	if migrated then
		env.BetterFriendlistDB = { contactMemory = { tags = {}, contacts = {} }, friendTagSettings = { enabled = true } }
		BFL.modules.DB:Initialize()
	end
	local tags = BFL.modules.FriendTags
	tags:Initialize()
	execute("BetterFriendlist_Tools/Modules/FriendTagEditor.lua")
	local editor = BFL.modules.FriendTagEditor
	local frame = {
		IsShown = function(self) return self.shown == true end,
		Show = function(self) self.shown = true end,
		Raise = function() end,
		ClearAllPoints = function(self) self.point = nil end,
		SetPoint = function(self, point) self.point = point end,
	}
	editor.EnsureFrame = function() return frame end
	editor.RefreshList = function() end
	editor.RefreshEditor = function(self) self:LoadState(tags:GetTagDefinition(self.selectedTagId)) end
	local multibyte = ("界"):rep(32)
	local longTag = assert(tags:CreateCustomTag(multibyte))
	equal(tags:GetTagDefinition(longTag).name, multibyte, "tag editor accepts 32 full characters")
	local id = assert(tags:CreateCustomTag("Teacher"))
	editor:Show(id)
	local schedule, refreshRequests = BFL.ScheduleFriendsListRefresh, 0
	BFL.ScheduleFriendsListRefresh = function() refreshRequests = refreshRequests + 1 end
	local sectionID = tags:GetChipProfile(id).section
	editor:ToggleSectionVisibility({ id = sectionID, hidden = false })
	equal(refreshRequests, 1, "hiding a section from the editor requests a friends-list refresh")
	equal(tags:GetSettings().sections[sectionID].hidden, true, "the editor hides the section")
	editor:ToggleSectionVisibility({ id = sectionID, hidden = true })
	equal(refreshRequests, 2, "showing a section from the editor requests a friends-list refresh")
	equal(tags:GetSettings().sections[sectionID].hidden, nil, "the editor shows the section")
	BFL.ScheduleFriendsListRefresh = schedule
	editor.filter = "teacher"
	local matching = editor:GetTagListGroups(editor:GetDefinitions())
	equal(matching[1].tags[1].id, id, "search matches the tag by name without changing its ID")
	editor.filter = "does not exist"
	equal(#editor:GetTagListGroups(editor:GetDefinitions()), 0, "an unmatched filter is empty")
	equal(editor.selectedTagId, id, "filtering keeps the selected tag")
	editor.filter = nil
	local state = editor.editState
	state.name = "Personal name"
	state.color = { r = .13, g = .77, b = .46, a = .9 }
	state.iconColor = { r = .8, g = .2, b = .7, a = 1 }
	state.iconMode, state.iconOptionID = "selected", nil
	state.iconType, state.iconValue, state.icon, state.texture = "texture", 1234567, 1234567, 1234567
	state.labelMode, state.labelValue = "custom", "Personal label"
	editor:MarkDraft()
	equal(tags:GetTagDefinition(id).name, "Teacher", "editing does not rename the saved tag")
	equal(editor:GetPreviewLabel(), "Personal label", "the preview uses the draft")
	assert(editor:CommitState())
	equal(tags:GetChipProfile(id).iconValue, 1234567, "first icon save")
	equal(tags:GetChipProfile(id).iconColor.b, .7, "icon color is saved independently from the chip color")
	equal(tags:GetTagDefinition(id).name, "Personal name", "custom name save")
	for _ = 1, 3 do
		tags:ClearCaches()
		editor:LoadState(tags:GetTagDefinition(id))
		equal(editor:GetPreviewIconProfile().iconValue, 1234567, "reopening retains the selected icon")
		editor.editState.iconOnlyChip = not editor.editState.iconOnlyChip
		editor:MarkDraft()
		assert(editor:CommitState())
		equal(tags:GetChipProfile(id).iconValue, 1234567, "unrelated commit retains the selected icon")
		equal(tags:GetChipProfile(id).chipLabel, "Personal label", "unrelated commit retains the label")
		equal(tags:GetTagDefinition(id).name, "Personal name", "unrelated commit retains the name")
		equal(tags:GetChipProfile(id).color.g, .77, "unrelated commit retains the custom color")
	end

	editor.editState.labelValue, editor.editState.name = "Learner :)", "Learner"
	editor.editState.color = { r = .2, g = .8, b = .6, a = 1 }
	editor:MarkDraft()
	editor:Refresh()
	equal(editor:GetPreviewLabel(), "Learner :)", "refresh keeps the pending label")
	equal(tags:GetChipProfile(id).chipLabel, "Personal label", "refresh does not commit the draft")

	local second = assert(tags:CreateCustomTag("Second"))
	editor.editState.color = { r = .7, g = .3, b = .1, a = 1 }
	editor:MarkDraft()
	editor:Show(second)
	equal(tags:GetChipProfile(id).color.r, .13, "opening another tag does not apply the previous color")
	equal(editor.editState.tagId, second, "editor now owns the second tag")
	editor.editState.name, editor.editState.labelMode, editor.editState.labelValue = "Helper", "custom", "Helper :)"
	editor:MarkDraft()
	editor:DiscardDraft()
	equal(editor.editState.name, "Second", "discard restores the selected tag")
	assert(editor.drafts[id] and not editor.drafts[second], "discard only clears the selected draft")
	editor.editState.name, editor.editState.labelMode, editor.editState.labelValue = "Helper", "custom", "Helper :)"
	editor:MarkDraft()
	local third = assert(tags:CreateCustomTag("Third", function() editor:Refresh() end))
	equal(tags:GetTagDefinition(second).name, "Second", "creating a tag does not apply other drafts")
	frame:SetPoint("TOPLEFT")
	editor:Show(third)
	equal(frame.point, "TOPLEFT", "creating a tag keeps the open editor in place")
	equal(editor:GetPreviewLabel(), "Third", "a new tag has its own preview")
	editor:Show(id)
	equal(editor.editState.color.r, .7, "returning to the first tag restores its draft")
	editor:SetLabelMode("icon_only")
	equal(editor:GetPreviewLabel(), "", "Icon Only hides text in the preview")
	editor:SetLabelMode("custom")
	equal(editor:GetPreviewLabel(), "Learner :)", "switching back restores the custom text")
	editor:SetLabelMode("default")
	equal(editor:GetPreviewLabel(), "Learner", "Tag Name follows the name draft")
	editor:SetLabelMode("icon_only")
	assert(tags:SetTagOrder({ third, second, id }))
	tags:ClearCaches()
	local menu = tags:GetMenuItems({ type = "bnet", uid = "bnet_Student#1234", battleTag = "Student#1234" })
	local customNames = {}
	for _, item in ipairs(menu) do
		if item.type == "checkbox" and (item.text == "Third" or item.text == "Second" or item.text == "Personal name") then
			customNames[#customNames + 1] = item.text
		end
	end
	equal(table.concat(customNames, ","), "Third,Second,Personal name", "the friend menu uses the editor order on a cold cache")
	local order = tags:GetChipProfile(id).order
	assert(editor:CommitState())
	equal(tags:GetChipProfile(id).order, order, "applying the draft keeps a newer tag order")
	equal(tags:GetChipProfile(id).chipLabel, "", "the saved tag displays only its icon")
	equal(editor.editState.labelValue, "Learner :)", "the editor reloads the inactive custom text")
	editor:Reset()
	equal(editor:GetPreviewLabel(), "Learner", "reset previews the tag name")
	equal(tags:GetChipProfile(id).chipLabel, "", "reset leaves the saved chip untouched before Apply")
	editor:DiscardDraft()
	equal(editor.editState.labelMode, "icon_only", "discard restores the saved mode after a reset")
	editor:Show(second)
	equal(editor:GetPreviewLabel(), "Helper :)", "applying the first draft leaves the second one intact")
	editor.editState.name = "Third"
	editor:MarkDraft()
	assert(not editor:CommitState(), "duplicate name prevents applying a draft")
	equal(tags:GetChipProfile(second).chipLabel, nil, "rejected rename leaves the chip profile untouched")
	editor.editState.name = "Helper"
	editor:MarkDraft()
	assert(editor:CommitState())
	local friend = { type = "bnet", uid = "bnet_Student#1234", battleTag = "Student#1234" }
	for _, tagID in ipairs({ id, second, third }) do assert(tags:SetCustomTagForFriend(friend, tagID, true)) end
	for _, tagID in ipairs({ third, second, id }) do
		assert(tags:SetCustomTagForFriend(friend, tagID, false))
		assert(tags:SetCustomTagForFriend(friend, tagID, true))
	end
	for _, surface in ipairs({ "row", "tooltip", "broker", "menu" }) do
		equal(#tags:GetTagsForFriend(friend, surface), 3, "all three custom tags survive assignment and surface cache rebuilds")
	end

	local deleteId = assert(tags:CreateCustomTag("To remove"))
	local offlineFriend = { type = "bnet", uid = "bnet_Offline#1234", battleTag = "Offline#1234", connected = false }
	local shown
	env.StaticPopup_Show = function(which, name, consequence, data)
		local popup = env.StaticPopupDialogs[which]
		shown = { name = name, consequence = consequence, text = string.format(popup.text, name, consequence), data = data, accept = popup.OnAccept }
	end
	editor:Initialize()
	editor:Show(deleteId)
	editor:ConfirmDelete()
	equal(shown.consequence, BFL.L.FRIEND_TAGS_EDITOR_DELETE_NO_ASSIGNMENTS, "an unassigned tag explains that no friends have it")
	assert(tags:SetCustomTagForFriend(friend, deleteId, true))
	editor:ConfirmDelete()
	equal(shown.consequence, BFL.L.FRIEND_TAGS_EDITOR_DELETE_ONE_ASSIGNMENT, "one friend uses the singular sentence")
	assert(tags:SetCustomTagForFriend(offlineFriend, deleteId, true))
	editor.editState.name = "Unsaved name"
	editor:MarkDraft()
	editor:ConfirmDelete()
	equal(shown.name, "To remove", "confirmation names the saved tag")
	local consequence = BFL.L.FRIEND_TAGS_EDITOR_DELETE_MANY_ASSIGNMENTS:format(2)
	equal(shown.consequence, consequence, "the plural sentence includes offline assignments")
	equal(shown.text, BFL.L.FRIEND_TAGS_EDITOR_DELETE_PROMPT:format("To remove", consequence), "confirmation combines the name and consequence")
	equal(tags:GetCustomTagAssignmentCount(deleteId), 2, "showing the confirmation does not delete anything")
	editor:Show(second)
	editor.editState.labelValue = "Keep this draft"
	editor:MarkDraft()
	shown.accept(nil, shown.data)
	equal(tags:GetTagDefinition(deleteId), nil, "accepting removes the target tag")
	equal(tags:GetCustomTagAssignmentCount(deleteId), 0, "accepting removes all assignments to the target")
	equal(tags:GetCustomTagAssignmentCount(id), 1, "deleting a tag keeps unrelated assignments")
	equal(editor.drafts[deleteId], nil, "deleting a tag clears its draft")
	equal(editor.selectedTagId, second, "accepting after switching tags preserves the selection")
	equal(editor.editState.labelValue, "Keep this draft", "deleting a tag preserves other drafts")

	tags:OnDatabaseImported()
	BFL.modules.DB:Initialize()
	equal(tags:GetChipProfile(id).iconValue, 1234567, "reload/normalization retains the selected icon")
	equal(tags:GetChipProfile(id).color.r, .7, "reload/normalization retains the color")
	equal(tags:GetTagDefinition(id).name, "Learner", "reload/normalization retains the name")
	equal(tags:GetChipProfile(second).chipLabel, "Helper :)", "another tag keeps its own label")
	local chosenRoleIcon = "Interface\\AddOns\\BetterFriendlist\\Icons\\zap"
	assert(tags:SetChipProfile("blizzard:damager", { replaceIcon = true, iconMode = "selected", iconType = "texture",
		iconValue = chosenRoleIcon, texture = chosenRoleIcon }))
	tags:OnDatabaseImported()
	equal(tags:GetChipProfile("blizzard:damager").iconValue, chosenRoleIcon, "role-icon migration preserves a deliberate current-format selection")
	-- Reconstruct the saved tables and load a fresh module, as after /reload.
	env.BetterFriendlistDB = env.CopyTable(env.BetterFriendlistDB)
	execute("Modules/FriendTags.lua")
	local restored = BFL.modules.FriendTags
	restored:Initialize()
	equal(restored:GetChipProfile(id).iconValue, 1234567, "fresh session retains the selected custom icon")
	equal(restored:GetChipProfile(id).color.r, .7, "fresh session retains the custom color")
	equal(restored:GetChipProfile(id).iconColor.g, .2, "fresh session retains the icon color")
	assert(restored:SetChipProfile(id, { iconColor = false }))
	equal(restored:GetChipProfile(id).iconColor, nil, "clearing the icon color restores the original icon")
	equal(restored:GetChipProfile(id).color.r, .7, "clearing the icon color preserves the chip color")
	equal(restored:GetTagDefinition(id).name, "Learner", "fresh session retains the renamed tag")
	equal(restored:GetChipProfile(id).chipLabel, "", "fresh session retains Icon Only")
	equal(restored:GetChipProfile(second).chipLabel, "Helper :)", "fresh session preserves the other tag independently")
	equal(restored:GetChipProfile("blizzard:damager").iconValue, chosenRoleIcon, "fresh session does not migrate away an explicit role icon")
	execute("BetterFriendlist_Tools/Modules/FriendTagEditor.lua")
	local reopened = BFL.modules.FriendTagEditor
	local pale = { r = .97, g = .9, b = .91, a = 1 }
	equal(reopened:GetReadableTextColor(pale).r, 0, "black text for pale chip")
	equal(reopened:GetReadableTextColor({ r = 0, g = .1, b = .3 }).g, 1, "white text for navy chip")
	equal(reopened:GetReadableTextColor({ r = 1, g = 1, b = 1, a = .1 }).b, 1, "transparent chip on black border")
	equal(pale.r, .97, "suggestions leave chosen color alone")
	reopened.selectedTagId = id
	reopened:LoadState(restored:GetTagDefinition(id))
	reopened:SetLabelMode("custom")
	equal(reopened:GetPreviewLabel(), "Learner :)", "custom text survives applying Icon Only and reloading")
	reopened:SetLabelMode("icon_only")
	local chooseIcon, choosePath, warning
	local button = {}
	reopened.frame = { IsShown = function() return true end }
	reopened.iconSelectButton = button
	reopened.iconInputRow = {
		SetShown = function(self, shown) self.shown = shown end,
	}
	local function NoOp() end
	local widget = { ClearAllPoints = NoOp, SetPoint = NoOp, Show = NoOp, GetHeight = function() return 32 end,
		GetChildren = function() end }
	local previewTags
	BFL.modules.FriendsList = { CreateSettingsSampleContext = function()
		return { RenderSettingsSample = function(_, _, _, _, data)
			previewTags = data.friend.settingsTagDefinitions
			return widget
		end }
	end }
	reopened.preview = {
		IsShown = function() return true end,
		title = { SetText = NoOp },
		compare = { SetText = NoOp, SetWidth = NoOp, SetShown = NoOp, GetFontString = function()
			return { GetStringWidth = function() return 40 end }
		end },
		rowHost = { GetWidth = function() return 245 end, SetHeight = NoOp },
		status = { SetText = function(self, text) self.label = text end },
		settingsLink = { SetShown = NoOp },
		empty = { SetText = function(_, text) warning = text end, SetHeight = NoOp, GetStringHeight = function() return 15 end },
	}
	BFL.ShowIconSelector = function(anchor, _, callback, options)
		equal(anchor, button, "the icon library uses the editor control as owner")
		equal(options.source, "tags", "the shared icon library opens with tag icons")
		chooseIcon, choosePath = callback, options.onCustomPath
	end
	reopened:OpenIconSelector(button)
	assert(chooseIcon, "the editor opens the shared icon library directly")
	equal(reopened:GetPreviewIcon(), 1234567, "opening the library leaves the current icon in place")
	reopened:SetIconMode("none")
	equal(reopened:GetPreviewIcon(), nil, "Remove Icon immediately changes the preview")
	equal(warning, BFL.L.FRIEND_TAGS_EDITOR_ICON_REQUIRED, "the preview explains why Icon Only is empty")
	equal(#previewTags, 0, "the sample row does not include an icon-only tag without an icon")
	reopened.previewSaved = true
	reopened:RefreshPreview()
	equal(previewTags[1].chipProfile.iconValue, 1234567, "comparing the saved state passes the saved icon to the row renderer")
	local prefs = env.BetterFriendlistDB.friendTagSettings
	local priorSection = reopened.savedState.section
	reopened.savedState.section = "probe"
	prefs.sections.probe = { hidden = true }
	reopened:RefreshVisiblePreview()
	assert(reopened.preview.status.label:find(BFL.L.TAG_REASON_SECTION, 1, true), "hidden section explained")
	equal(reopened.preview.settingsRoute, nil, "no misleading broker link for a hidden section")
	prefs.sections.probe = nil
	reopened.savedState.section = priorSection
	reopened:RefreshVisiblePreview()
	equal(#previewTags, 1, "section restored without editing the saved tag")
	reopened.previewSaved = false
	equal(restored:GetChipProfile(id).iconValue, 1234567, "Remove Icon does not change saved data before Apply")
	reopened:SetIconMode("custom")
	assert(reopened.iconInputRow.shown, "Custom Path reveals the field")
	assert(not reopened:CommitState(), "an empty custom path cannot apply")
	reopened.editState.customIconPath = "Interface\\Icons\\INV_Misc_QuestionMark"
	reopened:MarkDraft()
	reopened:SetIconMode("none")
	assert(not reopened.iconInputRow.shown, "Remove Icon hides the custom path field")
	reopened:SetIconMode("custom")
	equal(reopened:GetPreviewIcon(), "Interface\\Icons\\INV_Misc_QuestionMark", "switching back restores the draft path")
	reopened:OpenIconSelector(button)
	reopened:LoadState(restored:GetTagDefinition(second))
	chooseIcon(7654321)
	choosePath("Interface\\Icons\\Stale")
	assert(reopened:GetPreviewIcon() ~= 7654321, "a stale icon callback cannot write to another tag")
	assert(reopened.editState.customIconPath ~= "Interface\\Icons\\Stale", "a stale custom path cannot write to another tag")
	reopened:LoadState(restored:GetTagDefinition(id))
	reopened:OpenIconSelector(button)
	chooseIcon(7654321, { iconType = "texture", iconValue = 7654321, iconZoom = .2 })
	equal(reopened:GetPreviewIcon(), 7654321, "choosing an icon updates the current draft")
	equal(reopened:GetPreviewIconProfile().iconZoom, .2, "choosing an icon keeps its zoom metadata")
	equal(restored:GetChipProfile(id).iconValue, 1234567, "choosing a library icon still waits for Apply")
	reopened.EnsureFrame = function(self) return self.frame end
	reopened.RefreshList = function() end
	reopened.RefreshEditor = function(self) self:LoadState(restored:GetTagDefinition(self.selectedTagId)) end
	choosePath("Interface\\Icons\\INV_Misc_QuestionMark")
	equal(reopened.editState.iconMode, "custom", "the picker applies the custom path to the draft")
	equal(restored:GetChipProfile(id).iconValue, 1234567, "entering a path in the picker still waits for Apply")
	assert(reopened:CommitState())
	equal(restored:GetChipProfile(id).iconValue, "Interface\\Icons\\INV_Misc_QuestionMark", "Apply stores the chosen custom path")
	equal(reopened.editState.iconMode, "custom", "the applied path loads in Custom Icon Path mode")
	assert(restored:SetChipProfile(id, { rowVisible = true, tooltipVisible = false, brokerVisible = true }))
	reopened:LoadState(restored:GetTagDefinition(id))
	reopened.editState.visible = false
	reopened:MarkDraft()
	equal(restored:GetChipProfile(id).visible, true, "the master switch only edits the draft before Apply")
	assert(reopened:CommitState())
	for _, surface in ipairs({ "row", "tooltip", "broker" }) do
		equal(restored:ShouldIncludeTagOnSurface(restored:GetTagDefinition(id), surface), false, "the saved master hides " .. surface)
	end
	local hidden = restored:GetChipProfile(id)
	assert(hidden.rowVisible and not hidden.tooltipVisible and hidden.brokerVisible, "the master leaves individual selections intact")
	reopened.editState.visible = true
	reopened:MarkDraft()
	assert(reopened:CommitState())
	local definition = restored:GetTagDefinition(id)
	equal(restored:ShouldIncludeTagOnSurface(definition, "row"), true, "the friends list resumes its saved selection")
	equal(restored:ShouldIncludeTagOnSurface(definition, "tooltip"), false, "tooltips keep their unchecked state")
	equal(restored:ShouldIncludeTagOnSurface(definition, "broker"), true, "the broker resumes its saved selection")
end

-- Hover tracks the row, a row click pins it, and hovering a second row preserves the pin.
do
	local BFL, env, execute = make()
	execute("BetterFriendlist_Tools/Modules/FriendTagEditor.lua")
	local editor = BFL.modules.FriendTagEditor
	local function NoOp() end
	local function Row()
		return {
			EnableMouse = NoOp,
			CreateTexture = function() return { SetAllPoints = NoOp, Hide = NoOp } end,
			HookScript = function(self, script, callback) self[script] = callback end,
		}
	end
	editor.RefreshHelp = NoOp
	local over
	function BFL:IsRegionMouseOver(row) return row == over end
	env.C_Timer.After = function(_, callback) callback() end
	env.GetCursorPosition = function() return 100, 100 end
	local first, second = Row(), Row()
	editor:BindHelp(first, nil, "Chip Color", "Background")
	editor:BindHelp(second, nil, "Section", "Menu section", "section")
	over = first
	first:OnEnter()
	equal(editor.helpTopic.title, "Chip Color", "hover opens the matching help")
	first:OnMouseDown("LeftButton")
	first:OnMouseUp("LeftButton")
	equal(editor.pinnedHelpTopic, editor.helpTopic, "clicking row space pins the current help")
	over = second
	first:OnLeave()
	second:OnEnter()
	equal(editor.helpTopic.title, "Chip Color", "other rows cannot overwrite the pinned help")
	second:OnMouseDown("LeftButton")
	second:OnMouseUp("LeftButton")
	equal(editor.pinnedHelpTopic.target, "section", "clicking another row pins its preview target")
	second:OnMouseDown("LeftButton")
	second:OnMouseUp("LeftButton")
	equal(editor.pinnedHelpTopic, nil, "clicking a pinned row releases it")
	over = nil
	second:OnLeave()
	equal(editor.hoverHelpTopic, nil, "leaving the row removes the hover highlight")
end

-- A close request covers drafts on tags other than the current selection.
do
	local BFL, env, execute = make()
	local tags = BFL.modules.FriendTags
	tags:Initialize()
	execute("BetterFriendlist_Tools/Modules/FriendTagEditor.lua")
	local editor = BFL.modules.FriendTagEditor
	local frame = {
		shown = false,
		IsShown = function(self) return self.shown end,
		Show = function(self) self.shown = true end,
		Hide = function(self) self.shown = false end,
		Raise = function() end,
		ClearAllPoints = function() end,
		SetPoint = function() end,
	}
	editor.EnsureFrame = function(self) self.frame = frame; return frame end
	editor.RefreshList = function() end
	editor.RefreshEditor = function(self) self:LoadState(tags:GetTagDefinition(self.selectedTagId)) end
	local errorText
	editor.ShowDraftError = function(_, text) errorText = text end
	local popup, opened
	env.StaticPopup_Show = function(which)
		opened = which
		popup = env.StaticPopupDialogs[which]
	end
	editor:Initialize()
	local first = assert(tags:CreateCustomTag("First draft"))
	local second = assert(tags:CreateCustomTag("Second draft"))
	editor:Show(first)
	editor:RequestClose()
	equal(frame.shown, false, "a clean editor closes directly")
	equal(opened, nil, "a clean editor does not prompt")

	local function Edit(id, name, label)
		editor:Show(id)
		editor.editState.name = name
		editor.editState.labelMode = "custom"
		editor.editState.labelValue = label
		editor:MarkDraft()
	end
	Edit(first, "Same name", "First label")
	editor:Show(second)
	editor:RequestClose()
	equal(opened, "BFL_FRIEND_TAG_EDITOR_UNSAVED_CLOSE", "drafts on other tags trigger the close warning")
	equal(frame.shown, true, "the editor stays open while the prompt is visible")
	equal(popup.button1, BFL.L.FRIEND_TAGS_EDITOR_SAVE_ALL, "Save All is offered in the warning")
	Edit(second, "Same name", "Second label")
	popup.OnAccept()
	equal(frame.shown, true, "a conflicting batch leaves the editor open")
	equal(errorText, BFL.L.FRIEND_TAGS_EDITOR_DUPLICATE_NAME, "a conflict between drafts is explained")
	equal(tags:GetChipProfile(first).chipLabel, nil, "the first profile stays unchanged on failure")
	equal(tags:GetChipProfile(second).chipLabel, nil, "the second profile stays unchanged on failure")
	assert(editor.drafts[first] and editor.drafts[second], "both drafts survive validation failure")

	Edit(first, "Second draft", "First label")
	Edit(second, "First draft", "Second label")
	editor:SetIconMode("custom")
	editor.editState.customIconPath = ""
	editor:MarkDraft()
	popup.OnAccept()
	equal(editor.selectedTagId, second, "an invalid icon path selects the affected tag")
	equal(errorText, BFL.L.FRIEND_TAGS_EDITOR_ICON_PATH_REQUIRED, "the icon path error is shown")
	equal(tags:GetTagDefinition(first).name, "First draft", "an invalid icon path prevents every rename")
	editor:SetIconMode("none")
	editor:RequestClose()
	local version = BFL.SettingsVersion
	popup.OnAccept()
	equal(frame.shown, false, "successful Save All closes the editor")
	equal(next(editor.drafts), nil, "successful Save All clears the saved drafts")
	equal(tags:GetTagDefinition(first).name, "Second draft", "a batch can reuse a name freed by another draft")
	equal(tags:GetTagDefinition(second).name, "First draft", "both tag names are saved")
	equal(tags:GetChipProfile(first).chipLabel, "First label", "Save All commits the first label")
	equal(tags:GetChipProfile(second).chipLabel, "Second label", "Save All commits the second label")
	equal(BFL.SettingsVersion, version + 1, "a batch invalidates the shared settings once")

	Edit(first, "Discard first", "Discard this")
	Edit(second, "Discard second", "Discard this too")
	editor:RequestClose()
	popup.OnAlt()
	equal(frame.shown, false, "Discard and Close closes the editor")
	equal(next(editor.drafts), nil, "Discard and Close clears every draft")
	equal(tags:GetTagDefinition(first).name, "Second draft", "discard preserves the first saved name")
	equal(tags:GetChipProfile(second).chipLabel, "Second label", "discard preserves the second saved label")
end

-- Reinitializing a native menu row should read the current saved tag profile.
do
	local BFL = make()
	local tags = BFL.modules.FriendTags
	tags:Initialize()
	local id = assert(tags:CreateCustomTag("Menu tint"))
	local friend = { type = "wow", name = "MenuFriend", uid = "wow_MenuFriend-Realm" }
	local initializeIcon
	local submenu = {
		CreateTitle = function() end,
		CreateButton = function() return {} end,
		CreateCheckbox = function(_, label)
			return { AddInitializer = function(_, initializer)
				if label == "Menu tint" then initializeIcon = initializer end
			end }
		end,
	}
	assert(tags:PopulateMenuContent(submenu, friend, friend.uid))
	assert(initializeIcon)

	local function RenderIcon()
		local texture = {
			SetSize = function() end,
			SetPoint = function() end,
			SetTexCoord = function() end,
			SetTexture = function() end,
			Show = function() end,
			SetDesaturated = function(self, value) self.desaturated = value end,
			SetVertexColor = function(self, ...) self.color = { ... } end,
		}
		initializeIcon({ AttachTexture = function() return texture end })
		return texture
	end

	equal(RenderIcon().desaturated, false, "an uncolored custom tag keeps its original artwork")
	assert(tags:SetChipProfile(id, { iconColor = { r = .97, g = .03, b = 1, a = .8 } }))
	local tinted = RenderIcon()
	equal(tinted.desaturated, true, "an existing menu row uses the current custom tag tint")
	equal(tinted.color[1], .97, "the menu applies the saved red channel")
	equal(tinted.color[2], .03, "the menu applies the saved green channel")
	equal(tinted.color[3], 1, "the menu applies the saved blue channel")
	equal(tinted.color[4], .8, "the menu applies the saved alpha")
	assert(tags:SetChipProfile(id, { iconColor = false }))
	local reset = RenderIcon()
	equal(reset.desaturated, false, "resetting the saved tint restores the icon in the same menu")
	equal(table.concat(reset.color, ","), "1,1,1,1", "reset clears the vertex tint")
end

-- The original one-level tag menu must release its Blizzard scroll callback.
do
	local BFL, env = make()
	local tags = BFL.modules.FriendTags
	tags:Initialize()
	env.BaseScrollBoxEvents = { OnScroll = "OnScroll" }
	env.ProxyConvertableMixin = { ToProxy = function(owner) return owner.proxy end }
	local installedHooks = 0
	env.hooksecurefunc = function(owner, method, hook)
		local original = owner[method]
		owner[method] = function(...)
			original(...)
			hook(...)
		end
		installedHooks = installedHooks + 1
	end
	local friend = { type = "wow", name = "MenuFriend", uid = "wow_MenuFriend-Realm" }
	local function NewMenu()
		local menu = { rows = {} }
		function menu:AddInitializer(initializer) self.initializer = initializer end
		function menu:AddMenuReleasedCallback(released) self.released = released end
		function menu:EnumerateElementDescriptions() return ipairs(self.rows) end
		function menu:SetScrollMode(height) self.scrollHeight = height end
		function menu:CreateButton(text, callback)
			local element = NewMenu()
			element.text, element.action = text, callback
			self.rows[#self.rows + 1] = element
			return element
		end
		function menu:CreateCheckbox(text, checked, action)
			local element = self:CreateButton(text, action)
			element.checked = checked
			return element
		end
		function menu:CreateTitle(text) self:CreateButton(text) end
		function menu:CreateDivider() self:CreateButton("") end
		return menu
	end
	local tagId
	for index = 1, 38 do
		tagId = assert(tags:CreateCustomTag(string.format("Example tag %02d", index)))
	end
	local callbacks, trackedOwners = {}, setmetatable({}, { __mode = "v" })
	local scrollBox = {}
	function scrollBox:RegisterCallback(event, callback, owner)
		assert(event == "OnScroll")
		callbacks[owner] = callback
	end
	function scrollBox:UnregisterCallback(event, owner)
		assert(event == "OnScroll")
		callbacks[owner] = nil
	end
	local proxy, otherMenu = { ScrollBox = scrollBox }, { ScrollBox = scrollBox }
	local unrelatedOwner = { proxy = otherMenu, ToProxy = env.ProxyConvertableMixin.ToProxy }
	local unrelatedCallback = function() end
	scrollBox:RegisterCallback("OnScroll", unrelatedCallback, unrelatedOwner)
	for cycle = 1, 12 do
		local root = NewMenu()
		assert(tags:PopulateMenu(root, friend, friend.uid, "MenuFriend"))
		local tagMenu = root.rows[1]
		local targets = {}
		for _, row in ipairs(tagMenu.rows) do targets[row.text] = row end
		equal(tagMenu.scrollHeight, 320, "wide tag lists retain the original scroll height")
		equal(targets["Example tag 38"] ~= nil, true, "last tag remains in the same submenu")
		if cycle == 1 then
			targets["Example tag 38"].action()
			equal(tags:GetCustomTagIdSetForFriend(friend, friend.uid)[tagId], true, "tag actions still save from the same menu")
		end
		tagMenu.rows[1].initializer(nil, nil, proxy)
		local owner = { proxy = proxy, ToProxy = env.ProxyConvertableMixin.ToProxy }
		trackedOwners[cycle] = owner
		scrollBox:RegisterCallback("OnScroll", function() return owner end, owner)
		root.released(otherMenu)
		equal(callbacks[owner] ~= nil, true, "closing a different menu preserves the active callback")
		root.released(proxy)
		equal(callbacks[owner], nil, "closing Friend Tags unregisters its native callback")
		equal(callbacks[unrelatedOwner], unrelatedCallback, "other callbacks on the same scrollbox survive")
	end
	for _, kind in ipairs({ "single", "multi" }) do
		local dropdown = {}
		function dropdown:SetupMenu(generator) self.generate = generator end
		local options = { labels = { "One", "Two" }, values = { 1, 2 } }
		local function IsSelected() return false end
		local function SetSelected() end
		if kind == "single" then
			BFL.InitializeDropdown(dropdown, options, IsSelected, SetSelected, 150)
		else
			BFL.InitializeMultiSelectDropdown(dropdown, options, IsSelected, SetSelected, function() return "" end, 150)
		end

		local function Generate()
			local description = NewMenu()
			description.CreateRadio = description.CreateCheckbox
			dropdown.generate(dropdown, description)
			return description
		end

		local description = Generate()
		equal(description.scrollHeight, 150, kind .. " preserves the existing dropdown scroll height")
		local owner = { proxy = proxy, ToProxy = env.ProxyConvertableMixin.ToProxy }
		for _ = 1, 2 do
			description.rows[1].initializer(nil, nil, proxy)
			scrollBox:RegisterCallback("OnScroll", function() return owner end, owner)
			description = Generate()
		end
		-- Blizzard replaces the open dropdown's description without closing its frame.
		options.labels, options.values = {}, {}
		description = Generate()
		equal(#description.rows, 0, "a regenerated dropdown may be empty")
		description.released(proxy)
		equal(callbacks[owner], nil, kind .. " unregisters its callback after regeneration")
		equal(callbacks[unrelatedOwner], unrelatedCallback, kind .. " preserves unrelated callbacks")
	end

	collectgarbage("collect")
	equal(next(trackedOwners), nil, "closed native menu owners are collectible")
	equal(installedHooks, 1, "pooled scrollbox receives one hook across all openings")
end

-- Exercise the real assignment callbacks and the shared hint's navigation.
do
	local BFL, env, execute = make()
	execute("BetterFriendlist_Interactions/Modules/FeatureHints.lua")
	execute("BetterFriendlist_Interactions/Modules/FriendTagHints.lua")
	local tags, db, settings = BFL.modules.FriendTags, BFL.modules.DB, BFL.modules.Settings
	tags:Initialize()
	local hint, hidden, center, destination
	local hints = BFL.modules.FeatureHints
	hints.Show = function(_, options) hint = options; return true end
	hints.frame = { Hide = function() hidden = true end }
	settings.IsSettingsCenterEnabled = function() return center end
	settings.ShowSettingsCenter = function(_, page, control)
		destination = page .. "/" .. control
		return true
	end
	settings.ShowLegacy = function(_, category, section)
		destination = category .. "/" .. (section or "")
	end
	BFL.modules.FriendTagEditor = { Show = function(_, id) destination = id end }
	local tagId = assert(tags:CreateCustomTag("Example tag"))
	local friend = { type = "bnet", uid = "bnet_Example#1234", connected = true }
	local function Pick(text)
		for _, item in ipairs(tags:GetMenuItems(friend, friend.uid)) do
			if item.text == text then return item.func() end
		end
		error("missing menu entry " .. text)
	end
	local function Assign()
		assert(tags:SetCustomTagForFriend(friend, tagId, false))
		hint = nil
		Pick("Example tag")
		assert(tags:GetCustomTagIdSetForFriend(friend)[tagId], "the tag is assigned before the hint")
		return hint
	end
	equal(Assign(), nil, "visible row suppresses the hint")
	tags:SetSetting("showRowChips", false)
	equal(Assign(), nil, "visible tooltip suppresses the hint")
	tags:SetSetting("showTooltipChips", false)
	db:Set("brokerEnabled", true)
	equal(Assign(), nil, "visible broker detail suppresses the hint")
	db:Set("brokerEnabled", false)
	tags:SetSetting("enableDynamicTagGroups", true)
	equal(Assign(), nil, "visible dynamic group suppresses the hint")
	db:Set("hideEmptyGroups", true)
	friend.connected = false
	equal(Assign().entries[1].control, "friendTags.showRowChips", "a hidden dynamic group does not suppress the hint")
	BFL.modules.FriendsList = {
		ResolveFriendByUID = function() return friend end,
		MatchesCurrentView = function() return true end,
		cachedDisplayList = { { groupId = "tag:" .. tagId, onlineCount = 1 } },
	}
	equal(Assign(), nil, "an offline friend can join an already visible dynamic group")
	BFL.modules.FriendsList = nil
	db:Set("hideEmptyGroups", false)
	tags:SetSetting("enableDynamicTagGroups", false)
	hints:OpenEntry(Assign().entries[1])
	equal(destination, "13/friendTagsVisibility", "legacy opens the tag visibility section")
	equal(hidden, true, "navigation dismisses the hint")
	center = true
	local entry = Assign().entries[1]
	assert(entry.path:find(BFL.L.SETTINGS_CENTER_PAGE_FRIEND_TAGS, 1, true), "settings path follows Settings Center")
	hints:OpenEntry(entry)
	equal(destination, "13/friendTagsVisibility", "retired beta routing still opens the tag visibility section")

	tags:SetSetting("showRowChips", true)
	assert(tags:SetChipProfile(tagId, { visible = false }))
	hints:OpenEntry(Assign().entries[1])
	equal(destination, tagId, "editor opens the assigned tag directly")
	assert(tags:SetChipProfile(tagId, { visible = true, tooltipVisible = false }))
	db:Set("compactMode", true)
	tags:SetSetting("compactRowMode", "hidden")
	equal(Assign().entries[1].control, "friendTags.compactRowMode", "compact layout routes to its tag control")
	db:Set("infoFormatPreset", "disabled")
	equal(Assign().entries[1].legacySection, "friendInfoFormatting", "disabled info format points to the legacy section")
	db:Set("infoFormatPreset", "default")
	tags:SetSetting("compactRowMode", "icon_only")
	assert(tags:SetChipProfile(tagId, { replaceIcon = true, iconMode = "none", iconType = "none", iconValue = false }))
	equal(Assign().entries[1].control, "friendTags.compactRowMode", "icon-only layout explains a tag with only text")
	tags:SetSetting("compactRowMode", "hidden")
	db:Set("streamerModeActive", true)
	equal(#tags:GetMenuItems(friend, friend.uid), 0, "hidden tags cannot leak through the friend menu")
	equal(tags:PopulateMenu({ CreateButton = function() error("private submenu created") end }, friend),
		false, "hide the submenu and its count in Streamer Mode")
	hint = nil
	BFL.modules.FriendTagHints:OnAssigned(friend, { tagId })
	entry = hint.entries[1]
	equal(entry.text, BFL.L.FRIEND_TAG_HINT_STREAMER, "streamer suppression has its own message")
	equal(entry.onClick, nil, "privacy hint has no tag-specific editor action")
	equal(entry.control, "friendTags.showTagsInStreamerMode", "streamer hint points to visibility settings")
	db:Set("streamerModeActive", false)
	hint = nil
	Pick("Example tag")
	equal(hint, nil, "removing a tag produces no hint")
	assert(tags:SetCustomTagForFriend(friend, tagId, true))
	equal(hint, nil, "model-only assignments produce no hint")
	Pick(BFL.L.FRIEND_TAGS_CLEAR_ALL)
	equal(hint, nil, "clearing all tags produces no hint")
	Pick(BFL.L.FRIEND_TAGS_SELECT_ALL)
	assert(hint and hint.entries[1], "select all explains when the added tags are hidden")
	hint = nil
	Pick(BFL.L.FRIEND_TAGS_SELECT_ALL)
	equal(hint, nil, "select all does not hint when nothing was added")
	local popup = env.StaticPopupDialogs.BFL_FRIEND_TAGS_CREATE_CUSTOM_TAG
	popup.OnAccept({ EditBox = { GetText = function() return "New assigned tag" end } }, { friend = friend })
	assert(hint and hint.entries[1], "creating and assigning a hidden tag uses the same hint")
end

-- The editor and menu share named sections. Removing a built-in tag preserves
-- both its presentation and its assignments through bulk actions and reload.
do
	local BFL, env, execute = make()
	local tags = BFL.modules.FriendTags
	tags:Initialize()
	local raidTag, pvpTag = "blizzard:raiding", "blizzard:pvp"
	local friend = { type = "bnet", uid = "bnet_Test#1234", battleTag = "Test#1234" }
	assert(tags:SetBlizzardTagsForFriend(friend, { [raidTag] = true, [pvpTag] = true }))
	local mythic = assert(tags:CreateCustomTag("Mythic"))
	local normal = assert(tags:CreateCustomTag("Normal"))
	equal(tags:GetChipProfile(raidTag).section, "|interests", "built-in interest defaults to its menu section")
	equal(tags:GetChipProfile("blizzard:healer").section, "|roles", "built-in role defaults to its menu section")
	equal(tags:GetChipProfile(mythic).section, "|custom", "custom tags default to their menu section")
	assert(tags:SetChipProfiles({
		[raidTag] = { section = "Raid Nights", iconColor = { r = .8, g = .2, b = .7 } },
		[mythic] = { section = "  Raid Nights  " },
		[normal] = { section = "Raid Nights" },
	}))
	assert(tags:SetTagOrder({ mythic, raidTag, normal }))
	local groups = tags:GroupTagDefinitions(tags:GetAllTagDefinitions())
	equal(groups[1].id, "|interests", "the editor uses the menu's default sections")
	equal(groups[4].name, "Raid Nights", "section names are trimmed")
	equal(groups[4].tags[2].id, raidTag, "a section mixes built-in and custom tags in saved order")
	local function MenuSection()
		local section, collecting = {}
		for _, item in ipairs(tags:GetMenuItems(friend)) do
			if item.type == "title" then collecting = item.text == "Raid Nights"
			elseif collecting and item.type == "checkbox" then section[#section + 1] = item.text end
		end
		return table.concat(section, ",")
	end
	local raidLabel = tags:GetBlizzardTagLabel(raidTag)
	equal(MenuSection(), "Mythic," .. raidLabel .. ",Normal", "the friend menu uses the same section order")
	assert(tags:SetBlizzardTagRemoved(raidTag, true))
	equal(tags:GetTagDefinition(raidTag), nil, "a removed built-in tag disappears from the editor")
	equal(MenuSection(), "Mythic,Normal", "a removed built-in tag disappears from the menu")
	local assigned = tags:GetTagIdsForFriend(friend, "row")
	equal(table.concat(assigned, ","), pvpTag, "removed tags are excluded from friend chips")
	for _, item in ipairs(tags:GetMenuItems(friend)) do
		if item.text == BFL.L.FRIEND_TAGS_CLEAR_ALL then item.func(); break end
	end
	assigned = tags:GetBlizzardTagIdSetForFriend(friend)
	equal(assigned[raidTag], true, "bulk clear preserves an assignment for a removed built-in tag")
	equal(assigned[pvpTag], nil, "bulk clear clears an available built-in tag")
	local payload = tags:BuildSupportedBlizzardTagPayload(assigned)
	equal(payload[raidTag], true, "native updates retain the removed tag in their payload")

	local backup = env.CopyTable(env.BetterFriendlistDB)
	backup.exportVersion = 3
	local imported = assert(BFL.modules.DB:PrepareImportedProfile(backup))
	equal(imported.friendTagSettings.removedBlizzardTags[raidTag], true, "profile import retains removed built-in tags")
	equal(imported.friendTagProfiles[mythic].section, "Raid Nights", "profile import retains section membership")
	env.BetterFriendlistDB = imported
	execute("Modules/FriendTags.lua")
	tags = BFL.modules.FriendTags
	tags:Initialize()
	equal(tags:GetRemovedBlizzardTags()[1].id, raidTag, "removed tags stay removed after reload")
	assert(tags:SetBlizzardTagRemoved(raidTag, false))
	equal(tags:GetChipProfile(raidTag).section, "Raid Nights", "restoring a built-in tag retains its section")
	equal(tags:GetChipProfile(raidTag).iconColor.b, .7, "restoring a built-in tag retains its tint")
	equal(table.concat(tags:GetTagIdsForFriend(friend, "row"), ","), raidTag, "restoring a built-in tag restores its chip")
	assert(tags:SetChipProfile(raidTag, { section = false }))
	equal(tags:GetChipProfile(raidTag).section, nil, "a section can be cleared")
end

-- Section changes preserve assignments unless the user explicitly deletes custom tags.
do
	local BFL, env, execute = make()
	local tags = BFL.modules.FriendTags
	local raidTag = "blizzard:raiding"
	env.BetterFriendlistDB.friendTagProfiles = { [raidTag] = { section = "Old Raid" } }
	tags:Initialize()
	local friend = { type = "bnet", uid = "bnet_Test#1234", battleTag = "Test#1234" }
	local custom = assert(tags:CreateCustomTag("Custom raid tag"))
	local empty = assert(tags:CreateTagSection("Empty"))
	equal(tags:CreateTagSection(" Empty "), nil, "duplicate sections are rejected after trimming")
	equal(tags:GetTagSections()[5].id, "Old Raid", "legacy sections migrate from tag profiles")
	assert(tags:SetChipProfile(custom, { section = "Old Raid" }))
	assert(tags:SetTagSectionOrder({ "Old Raid", "|roles", "|custom", "|interests", empty }))
	assert(tags:SetBlizzardTagsForFriend(friend, { [raidTag] = true }))
	assert(tags:SetCustomTagForFriend(friend, custom, true))

	local function GetMenuEntry(text)
		for _, item in ipairs(tags:GetMenuItems(friend)) do
			if item.text == text then return item end
		end
	end
	local menu = tags:GetMenuItems(friend)
	equal(menu[4].text, "Old Raid", "the menu uses the saved section order")
	assert(tags:SetTagSectionHidden("Old Raid", true))
	local beforeHiddenProfile = env.CopyTable(tags:GetChipProfile(custom))
	for _, surface in ipairs({ "row", "tooltip", "broker", "group", "search" }) do
		equal(tags:ShouldIncludeTagOnSurface(tags:GetTagDefinition(custom), surface), false, "hidden sections suppress " .. surface)
		equal(tags:ShouldIncludeTagOnSurface(tags:GetTagDefinition(raidTag), surface), false, "hidden sections suppress built-in " .. surface)
	end
	equal(GetMenuEntry("Old Raid"), nil, "the hidden section title is omitted")
	equal(GetMenuEntry("Custom raid tag"), nil, "the hidden section tags are omitted")
	GetMenuEntry(BFL.L.FRIEND_TAGS_CLEAR_ALL).func()
	equal(tags:GetBlizzardTagIdSetForFriend(friend)[raidTag], true, "clear all preserves hidden built-in tags")
	equal(tags:GetCustomTagIdSetForFriend(friend)[custom], true, "clear all preserves hidden custom tags")
	assert(tags:SetCustomTagForFriend(friend, custom, false))
	GetMenuEntry(BFL.L.FRIEND_TAGS_SELECT_ALL).func()
	equal(tags:GetCustomTagIdSetForFriend(friend)[custom], nil, "select all skips hidden custom tags")
	assert(tags:SetCustomTagForFriend(friend, custom, true))

	local backup = env.CopyTable(env.BetterFriendlistDB)
	backup.exportVersion = 3
	env.BetterFriendlistDB = assert(BFL.modules.DB:PrepareImportedProfile(backup))
	execute("Modules/FriendTags.lua")
	tags = BFL.modules.FriendTags
	tags:Initialize()
	local sections = tags:GetTagSections()
	equal(sections[1].id, "Old Raid", "section order survives import and reload")
	equal(sections[1].hidden, true, "section visibility survives import and reload")
	equal(sections[5].id, empty, "empty sections survive import and reload")
	assert(tags:SetTagSectionHidden("Old Raid", false))
	assert(GetMenuEntry("Custom raid tag"), "showing the section restores menu entries")
	for _, surface in ipairs({ "row", "tooltip", "broker", "group" }) do
		equal(tags:ShouldIncludeTagOnSurface(tags:GetTagDefinition(custom), surface), true, "showing a section restores " .. surface)
	end
	for _, key in ipairs({ "visible", "rowVisible", "tooltipVisible", "brokerVisible" }) do
		equal(tags:GetChipProfile(custom)[key], beforeHiddenProfile[key], "section hiding preserves " .. key)
	end

	assert(tags:DeleteTagSection("Old Raid", false))
	equal(tags:GetChipProfile(raidTag).section, nil, "keeping a built-in tag leaves it unassigned")
	equal(tags:GetChipProfile(custom).section, nil, "keeping a custom tag leaves it unassigned")
	equal(tags:GetCustomTagIdSetForFriend(friend)[custom], true, "keeping tags preserves assignments")
	local groups = tags:GroupTagDefinitions(tags:GetAllTagDefinitions())
	equal(groups[#groups].id, "", "unassigned tags have their own editor block")
	assert(tags:DeleteTagSection("|interests", true))
	equal(tags:GetTagDefinition(raidTag).id, raidTag, "deleting the default section skips an explicitly unassigned tag")
	assert(tags:SetChipProfiles({ [raidTag] = { section = empty }, [custom] = { section = empty } }))
	assert(tags:DeleteTagSection(empty, true))
	equal(tags:GetTagDefinition(custom), nil, "deleting the section deletes its custom tags")
	equal(tags:GetCustomTagIdSetForFriend(friend)[custom], nil, "deleting custom tags clears their assignments")
	equal(tags:GetTagDefinition(raidTag), nil, "deleting the section removes its built-in tags")
	equal(tags:GetBlizzardTagIdSetForFriend(friend)[raidTag], true, "built-in assignments remain restorable")
	assert(tags:SetBlizzardTagRemoved(raidTag, false))
	equal(tags:GetChipProfile(raidTag).section, nil, "restoring a tag does not restore its deleted section")
end

-- The comparison surface formats its own inputs without saving the alternate.
do
	local BFL = make()
	local tags = BFL.modules.FriendTags
	local fixture = tags:CreateSettingsTagExamples("Example", true)
	local settings = { enabled = true, maxTooltipChips = 1 }
	local savedLimit = tags:GetSetting("maxTooltipChips")
	equal(#fixture, 21, "the fixture can demonstrate the full tooltip limit")
	equal(tags:GetSettingsSampleTagText("tooltip", settings, fixture), fixture[1].name .. ", +20",
		"the compare tooltip uses the production overflow format")
	settings.showTooltipChips = false
	equal(tags:GetSettingsSampleTagText("tooltip", settings, fixture), nil, "disabling tooltip chips hides them")
	equal(tags:GetSettingsSampleTagText("broker", settings, fixture), fixture[1].name .. ", +20",
		"tooltip chip visibility does not hide chips from the Broker")
	settings.showBrokerChips = false
	equal(tags:GetSettingsSampleTagText("broker", settings, fixture), nil, "the Broker has its own chip visibility")
	settings.includeCustomTagsInSearch = false
	equal(tags:GetSettingsSampleTagText("search", settings, { fixture[#fixture] }), nil, "custom tags can be excluded from search")
	equal(tags:GetSettingsSampleTagText("search", settings, { fixture[1] }), fixture[1].name,
		"Blizzard tags stay searchable when custom tags are excluded")
	equal(tags:GetSetting("maxTooltipChips"), savedLimit, "trying a different tooltip limit does not change its saved value")
end

-- Keep existing model/migration contracts in the offline regression gate too.
do
	local BFL, env, execute = make()
	execute("BetterFriendlist_Tools/Modules/FriendTagEditor.lua")
	local source = read("BetterFriendlist_DevTools/Modules/TestSuite.lua"):gsub("return TestSuite%s*$", "RegisterBuiltInTests(); return TestSuite")
	local suite = assert(load(source, "@production existing tag contracts", "t", env))("BetterFriendlist", BFL)
	local contracts = 0
	local requiresNativeLayout = {
		FriendTags_RowCacheTracksStreamerMode = true,
		FriendTags_RowChipLayoutAndDynamicGroupContext = true,
		FriendTags_NativeSurfacesRemainActiveWhenFeatureDisabled = true,
		FriendTags_DynamicTagGroupCollapseState = true,
	}
	for _, test in ipairs(suite.tests.data) do
		if test.name:match("^FriendTags_") and not requiresNativeLayout[test.name] then
			local ok, err = pcall(test.action, suite.Validator)
			assert(ok, test.name .. ": " .. tostring(err))
			contracts = contracts + 1
		end
	end
	assert(contracts >= 16, "existing tag coverage unexpectedly shrank")
	io.write("[OK] Existing tag contracts: " .. contracts .. " cases\n")
end
do
	local BFL,env=make()
	local tags=BFL.modules.FriendTags
	equal(tags:GetSetting("dynamicTagGroupFilter"),"all","existing profiles retain all contacts by default")
	tags:SetSetting("dynamicTagGroupFilter","same_flavor_online")
	equal(tags:GetSetting("dynamicTagGroupFilter"),"same_flavor_online","new grouping preference persists")
	equal(env.BetterFriendlistDB.friendTagSettings.dynamicTagGroupFilter,"same_flavor_online","preference is stored in the friend tag profile")
	local imported=assert(BFL.modules.DB:PrepareImportedProfile({exportVersion=3,customGroups={},friendGroups={},friendTagSettings={dynamicTagGroupFilter="same_flavor_online"}}))
	equal(imported.friendTagSettings.dynamicTagGroupFilter,"same_flavor_online","profile imports retain the grouping preference")
	tags:SetSetting("dynamicTagGroupFilter","unknown-future-value")
	equal(tags:GetSetting("dynamicTagGroupFilter"),"all","invalid imported modes preserve the established behavior")
end
-- Broker cells use the shared tag visibility and group preferences.
do
	local BFL, env, execute = make()
	local tags = BFL.modules.FriendTags
	tags:Initialize()
	execute("Modules/TagChips.lua")
	BFL.modules.FriendsList = {
		settingsCache = {},
		GetDisplayName = function(_, friend) return friend.name end,
	}
	local chips = BFL.modules.TagChips
	local friend = { type = "bnet", name = "Test", uid = "bnet_Test#1234", battleTag = "Test#1234", connected = true }
	local groupTag = assert(tags:CreateCustomTag("Group Tag"))
	local hiddenTag = assert(tags:CreateCustomTag("Hidden Tag"))
	local section = assert(tags:CreateTagSection("Broker test section"))
	assert(tags:SetChipProfile(hiddenTag, { section = section, rowVisible = false }))
	assert(tags:SetCustomTagForFriend(friend, groupTag, true))
	assert(tags:SetCustomTagForFriend(friend, hiddenTag, true))
	local groupId = "tag:" .. groupTag
	assert(tags:SetChipProfile(hiddenTag, { rowVisible = true }))
	tags:SetSetting("hideDynamicGroupTagChip", true)
	assert(tags:SetTagSectionHidden(section, true))
	env.BetterFriendlistDB.streamerModeActive = true
	tags:SetSetting("showTagsInStreamerMode", true)
	local function BrokerTags(group)
		return chips:GetVisibleRowTags(friend, {}, group, "broker")
	end
	tags:SetSetting("hideAllDynamicGroupTagChips", false)
	equal(#BrokerTags("nogroup"), 1, "broker cells use the same section visibility as rows")
	equal(#BrokerTags(groupId), 0, "broker cells can hide their group tag without changing its assignment")
	tags:SetSetting("enableDynamicTagGroups", true)
	env.BetterFriendlistDB.groupStates = { [groupId] = true }
	local groups, ids = tags:GetDynamicGroups("broker")
	equal(ids[groupTag], groupId, "broker uses the roster's stable tag group ID")
	equal(ids[hiddenTag], nil, "hidden sections do not create broker groups")
	local collapsed
	for _, group in ipairs(groups) do if group.id == groupId then collapsed = group.collapsed end end
	equal(collapsed, true, "the broker uses the same collapsed tag group state as the roster")
	assert(tags:SetChipProfile(groupTag, { brokerVisible = false }))
	equal(#BrokerTags("nogroup"), 0, "per-tag broker visibility hides chips")
	groups, ids = tags:GetDynamicGroups("broker")
	equal(ids[groupTag], nil, "per-tag broker visibility hides its dynamic group")
	equal(#chips:GetVisibleRowTags(friend, { settingsCache = {} }, "nogroup", "row"), 1,
		"broker visibility leaves roster rows alone")
	assert(tags:SetChipProfile(groupTag, { brokerVisible = true }))
	tags:SetSetting("showTagsInStreamerMode", false)
	equal(#BrokerTags("nogroup"), 0, "streamer mode hides broker chips")
	equal(#tags:GetDynamicGroups("broker"), 0, "streamer mode hides tag group names")
	tags:SetSetting("showTagsInStreamerMode", true)
	tags:SetSetting("showBrokerChips", false)
	equal(#BrokerTags("nogroup"), 0, "the broker setting independently hides broker chips")
	equal(#tags:GetDynamicGroups("broker"), 0, "the broker setting also hides broker tag groups")
end
do
	local _, env = make()
	local source = read("BetterFriendlist_Tools/Modules/FriendTagEditor.lua")
	local first = assert(source:find("local function NormalizeIconZoom", 1, true))
	local last = assert(source:find("local function CopyIconProfile", first, true))
	local resolve = assert(load(source:sub(first, last - 1) .. "\nreturn ResolveStoredIconMode", "@custom icon reopening", "t", env))()
	equal(resolve({ iconType = "texture", iconValue = "custom-path" }, {}, nil), "custom", "reopening an older custom icon never calls a missing global")
	equal(resolve({ iconType = "texture", iconValue = "custom-path", iconZoom = .2 }, {}, nil), "selected", "older zoomed icons retain their selected mode")
end
do
	local BFL,env=make()
	local tags=BFL.modules.FriendTags
	equal(tags:GetSetting("dynamicTagGroupFilter"),"all","existing profiles retain all contacts by default")
	tags:SetSetting("dynamicTagGroupFilter","same_flavor_online")
	equal(tags:GetSetting("dynamicTagGroupFilter"),"same_flavor_online","new grouping preference persists")
	equal(env.BetterFriendlistDB.friendTagSettings.dynamicTagGroupFilter,"same_flavor_online","preference is stored in the friend tag profile")
	local imported=assert(BFL.modules.DB:PrepareImportedProfile({exportVersion=3,customGroups={},friendGroups={},friendTagSettings={dynamicTagGroupFilter="same_flavor_online"}}))
	equal(imported.friendTagSettings.dynamicTagGroupFilter,"same_flavor_online","profile imports retain the grouping preference")
	tags:SetSetting("dynamicTagGroupFilter","unknown-future-value")
	equal(tags:GetSetting("dynamicTagGroupFilter"),"all","invalid imported modes preserve the established behavior")
end
-- Table cells and custom format fields use the same row visibility as Modern.
do
	local BFL, env, execute = make()
	local tags = BFL.modules.FriendTags
	tags:Initialize()
	execute("Modules/TagChips.lua")
	execute("Data/TableColumns.lua")
	execute("BetterFriendlist_TableView/TableView.lua")
	BFL.modules.FriendsList = {
		settingsCache = {},
		GetDisplayName = function(_, friend) return friend.name end,
	}
	local model = BFL.modules.TableView
	local friend = { type = "bnet", name = "Test", uid = "bnet_Test#1234", battleTag = "Test#1234", connected = true }
	local groupTag = assert(tags:CreateCustomTag("Group Tag"))
	local hiddenTag = assert(tags:CreateCustomTag("Hidden Tag"))
	local section = assert(tags:CreateTagSection("Table test section"))
	assert(tags:SetChipProfile(hiddenTag, { section = section, rowVisible = false }))
	assert(tags:SetCustomTagForFriend(friend, groupTag, true))
	assert(tags:SetCustomTagForFriend(friend, hiddenTag, true))
	local groupId = "tag:" .. groupTag
	local function RowTags(group)
		local context = model:Context("friends", friend, group)
		return model:Cell({ format = "%tags%" }, context)
	end
	equal(RowTags("nogroup"), "Group Tag", "the Table tags token respects per-tag row visibility")
	assert(tags:SetChipProfile(hiddenTag, { rowVisible = true }))
	tags:SetSetting("hideDynamicGroupTagChip", true)
	equal(RowTags(groupId), "Hidden Tag", "a dynamic group hides its own tag only")
	equal(RowTags("nogroup"), "Group Tag, Hidden Tag", "both tags stay visible in the regular group")
	tags:SetSetting("hideAllDynamicGroupTagChips", true)
	equal(RowTags(groupId), "", "a dynamic group can hide all its row tags")
	assert(tags:SetTagSectionHidden(section, true))
	equal(RowTags("nogroup"), "Group Tag", "Table respects hidden tag sections")
	tags:SetSetting("showRowChips", false)
	equal(RowTags("nogroup"), "", "the row visibility toggle also hides the Table tags token")
	tags:SetSetting("showRowChips", true)
	env.BetterFriendlistDB.streamerModeActive = true
	tags:SetSetting("showTagsInStreamerMode", false)
	equal(RowTags("nogroup"), "", "streamer mode hides row tags unless explicitly allowed")
	tags:SetSetting("showTagsInStreamerMode", true)
	equal(RowTags("nogroup"), "Group Tag", "streamer opt-in restores visible row tags")

	local chips = BFL.modules.TagChips
	local function BrokerTags(group)
		return chips:GetVisibleRowTags(friend, {}, group, "broker")
	end
	tags:SetSetting("hideAllDynamicGroupTagChips", false)
	equal(#BrokerTags("nogroup"), 1, "broker cells use the same section visibility as rows")
	equal(#BrokerTags(groupId), 0, "broker cells can hide their group tag without changing its assignment")
	tags:SetSetting("enableDynamicTagGroups", true)
	env.BetterFriendlistDB.groupStates = { [groupId] = true }
	local groups, ids = tags:GetDynamicGroups("broker")
	equal(ids[groupTag], groupId, "broker uses the roster's stable tag group ID")
	equal(ids[hiddenTag], nil, "hidden sections do not create broker groups")
	local collapsed
	for _, group in ipairs(groups) do if group.id == groupId then collapsed = group.collapsed end end
	equal(collapsed, true, "the broker uses the same collapsed tag group state as the roster")
	assert(tags:SetChipProfile(groupTag, { brokerVisible = false }))
	equal(#BrokerTags("nogroup"), 0, "per-tag broker visibility hides chips")
	groups, ids = tags:GetDynamicGroups("broker")
	equal(ids[groupTag], nil, "per-tag broker visibility hides its dynamic group")
	equal(RowTags("nogroup"), "Group Tag", "broker visibility leaves roster rows alone")
	assert(tags:SetChipProfile(groupTag, { brokerVisible = true }))
	tags:SetSetting("showTagsInStreamerMode", false)
	equal(#BrokerTags("nogroup"), 0, "streamer mode hides broker chips")
	equal(#tags:GetDynamicGroups("broker"), 0, "streamer mode hides tag group names")
	tags:SetSetting("showTagsInStreamerMode", true)
	tags:SetSetting("showBrokerChips", false)
	equal(#BrokerTags("nogroup"), 0, "the broker setting independently hides broker chips")
	equal(#tags:GetDynamicGroups("broker"), 0, "the broker setting also hides broker tag groups")
end

-- The two editors share tag and section order while ordinary groups keep priority slots.
do
	local BFL = make()
	local db, tags, groups = BFL.modules.DB, BFL.modules.FriendTags, BFL.modules.Groups
	tags:Initialize()
	tags:SetSetting("enabled", true)
	tags:SetSetting("enableDynamicTagGroups", true)
	for _, section in ipairs(tags:GetTagSections()) do tags:SetTagSectionHidden(section.id, true) end
	local first = assert(tags:CreateTagSection("First"))
	local second = assert(tags:CreateTagSection("Second"))
	local a = assert(tags:CreateCustomTag("Alpha"))
	local b = assert(tags:CreateCustomTag("Beta"))
	local c = assert(tags:CreateCustomTag("Gamma"))
	local hidden = assert(tags:CreateCustomTag("Hidden"))
	assert(tags:SetChipProfiles({
		[a] = { section = first }, [b] = { section = first, brokerVisible = false },
		[c] = { section = second }, [hidden] = { section = first, visible = false },
	}))
	assert(tags:SetTagOrder({ a, hidden, b, c }))
	groups.groups = { custom = { id = "custom", name = "Custom", order = 50 } }
	db:Set("groupOrder", { "tag:" .. a, "custom", "tag:" .. c, "tag:" .. b, "nogroup" })

	local function layout()
		local ordered, rank, rows = groups:GetDisplayOrder(groups:GetDisplayGroups())
		local sections = {}
		for _, row in ipairs(rows) do
			if row.members then sections[row.tagSection.id] = row end
		end
		return ordered, rank, rows, sections
	end
	local order, rank, rows, sections = layout()
	equal(order[1].tagId, a, "first tag uses its section slot")
	equal(order[2].tagId, b, "tags in the same section form a single block")
	equal(order[3].id, "custom", "regular groups retain their relative positions")
	equal(groups:MoveOrderEntry(sections[first].members, sections[first].members[2], sections[first].members[1], false),
		true, "the upper half inserts before the target")
	equal(groups:MoveOrderEntry(sections[first].members, sections[first].members[1], sections[first].members[2], false),
		false, "dropping on the existing boundary keeps the order")
	groups:SaveOrderRows(rows)
	local definitions = tags:GetAllTagDefinitions()
	local visibleOrder = {}
	for _, tag in ipairs(definitions) do
		if tag.id == a or tag.id == b or tag.id == hidden then visibleOrder[#visibleOrder + 1] = tag.id end
	end
	equal(table.concat(visibleOrder, ","), table.concat({ b, hidden, a }, ","), "Groups reorders tags in the editor and preserves hidden slots")
	equal(tags:GetChipProfile(b).section, first, "sorting does not transfer a tag to another section")

	order, rank, rows, sections = layout()
	assert(groups:MoveOrderEntry(rows, sections[second], sections[first], false))
	groups:SaveOrderRows(rows)
	local namedOrder = {}
	for _, section in ipairs(tags:GetTagSections()) do
		if section.id == first or section.id == second then namedOrder[#namedOrder + 1] = section.id end
	end
	equal(table.concat(namedOrder, ","), "Second,First", "dragging a block updates the editor's section order")
	order, rank = layout()
	equal(order[1].tagId, c, "moving a section advances all of its members")
	-- Filter after ordering so the broker uses the same section slots.
	local brokerGroups = groups:GetDisplayGroups("broker")
	local brokerOrder = groups:GetDisplayOrder(brokerGroups, "broker")
	equal(brokerOrder[1].id, order[1].id, "broker visibility does not move a section's slot")
	for _, row in ipairs(brokerOrder) do equal(row.tagId == b, false, "broker excludes its hidden tag") end

	local editOrder = {}
	for _, section in ipairs(tags:GetTagSections()) do
		editOrder[#editOrder + 1] = section.id == first and second or section.id == second and first or section.id
	end
	assert(tags:SetTagSectionOrder(editOrder))
	assert(tags:SetTagOrder({ a, hidden, b, c }))
	order, rank = layout()
	equal(order[1].tagId, a, "editor section and tag reordering immediately updates combined priority")
	equal(order[2].tagId, b, "editor reorders within the existing section")
	equal(rank["tag:" .. b], 2, "highest-group membership consumes the same priority order")
end

do
	local BFL, env, execute = make()
	local tags = BFL.modules.FriendTags
	tags:Initialize()
	tags:SetSetting("enabled", true)
	local first = assert(tags:CreateCustomTag("Reuse first"))
	local second = assert(tags:CreateCustomTag("Reuse second"))
	local friend = { type = "wow", uid = "wow_Menu-Area", name = "Menu-Area" }
	local builds, profileReads = 0, 0
	local group = tags.GroupTagDefinitions
	local profile = tags.GetChipProfile
	function tags:GroupTagDefinitions(...)
		builds = builds + 1
		return group(self, ...)
	end
	function tags:GetChipProfile(...)
		profileReads = profileReads + 1
		return profile(self, ...)
	end
	local function IconGetter()
		for _, item in ipairs(tags:GetMenuItems(friend)) do
			if item.text == "Reuse first" then return item.getIconProfile end
		end
	end
	local icon = assert(IconGetter())
	profileReads = 0
	for _ = 1, 100 do
		assert(IconGetter())()
		icon()
	end
	equal(builds, 1, "opening a hundred menus reuses the same immutable tag section layout")
	equal(profileReads, 0, "submenu repaint uses resolved profiles during one definition generation")
	tags:Invalidate("smoke")
	assert(icon())
	equal(builds, 1, "an old visible menu does not rebuild the tag groups to refresh an icon")
	assert(IconGetter())()
	equal(builds, 2, "the next menu sees refreshed tag definitions")
	for i = 1, 2100 do tags:InvalidateFriendAssignment(nil, "wow_Transient" .. i .. "-Area") end
	equal(tags.friendAssignmentVersionCount <= 2048, true, "retired identities cannot grow the epoch map without limit")
	equal(tags:GetFriendAssignmentVersion(friend) > 0, true, "eviction invalidates older consumers instead of reusing stale data")

	execute("BetterFriendlist_Tools/Modules/FriendTagEditor.lua")
	local editor = BFL.modules.FriendTagEditor
	editor:Initialize()
	local function testWidget()
		return {
			SetText = function(self, value) self.value = value end,
			SetValue = function(self, value) self.value = value end,
			SetShown = function(self, value) self.shown = value end,
			Hide = function(self) self.shown = false end,
			Show = function(self) self.shown = true end,
			SetHeight = function() end,
			SetAllPoints = function() end,
		}
	end
	local nativeFrames = 0
	env.CreateFrame = function()
		nativeFrames = nativeFrames + 1
		return testWidget()
	end
	local frame = { editorContent = testWidget(), detailTitle = testWidget(), source = testWidget(), removeTag = {},
		detailScroll = { UpdateScrollChildRect = function() end } }
	editor.frame = frame
	editor.EnsureFrame = function() return frame end
	local components = { CreateHeader = testWidget }
	BFL.SettingsComponents = components
	BFL.SetDropdownText = function() end
	editor.BindHelp = function() end
	editor.LayoutEditorRows = function() end
	editor.RefreshHelp = function() end
	editor.RefreshPreview = function() end
	editor.RefreshAppearance = function() end
	editor.UpdateIconControls = function() end
	editor.UpdateLabelControls = function() end
	editor.UpdateSectionControl = function() end
	editor.UpdateVisibilityControls = function() end
	editor.CreateLabeledInput = function(self, _, _, _, _, apply)
		self.testSetName = apply
		return testWidget(), testWidget()
	end
	editor.CreateIconControls = function(self) self.iconInputRow = testWidget() end
	editor.CreateLabelControls = function(self)
		self.labelChoices = { values = {}, labels = {} }
		self.iconOnlyChipHolder, self.labelInputRow = testWidget(), testWidget()
	end
	editor.CreateColorControl = function() end
	editor.CreateSectionControl = function() end
	editor.CreateVisibilityControls = function() end
	for i = 1, 100 do
		editor.selectedTagId = i % 2 == 0 and second or first
		editor:RefreshEditor()
	end
	equal(nativeFrames, 1, "switching editor selections reuses the native control subtree")
	equal(editor.nameRow.value, "Reuse second", "reused input shows the current tag name")
	editor.testSetName("Edited second")
	equal(editor.editState.name, "Edited second", "reused input edits the current tag")
	editor.selectedTagId = first
	editor:RefreshEditor()
	equal(editor.editState.name, "Reuse first", "reused callback does not change the previous tag")
end

io.write("[OK] Friend tag persistence: " .. checks .. " checks\n")
