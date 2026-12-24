-- Modules/DarkTheme.lua
-- Aurora-inspired dark theme coverage for BFL-owned UI

local _, namespace = ...
local BFL = namespace.BFL
local DarkTheme = BFL:RegisterModule("DarkTheme", {})

local SETTINGS_SCROLLBAR_RESERVE = 30
local SETTINGS_SCROLLBAR_RIGHT_OFFSET_X = -3
local SETTINGS_SCROLLBAR_TRACK_TOP_OFFSET_Y = -22
local SETTINGS_SCROLLBAR_TRACK_BOTTOM_OFFSET_Y = 22
local SETTINGS_SCROLLBAR_BUTTON_TOP_OFFSET_Y = -4
local SETTINGS_SCROLLBAR_BUTTON_BOTTOM_OFFSET_Y = 4
local HELP_SCROLLBAR_TOP_OFFSET_Y = 3
local HELP_SCROLLBAR_BOTTOM_OFFSET_Y = 1
local MODERN_BUTTON_INSETS = { left = 0, right = 0, top = 0, bottom = 0 }

local function GetEngine()
	return BFL:GetModule("SkinEngine")
end

local PALETTE_ONLY_REAPPLY_REASONS = {
	["custom-theme-reset-color"] = true,
	["reset-dark-theme"] = true,
	["reset-custom-theme"] = true,
	["settings-designer"] = true,
	["msuf-appearance"] = true,
}

local function IsPaletteOnlyReapply(reason)
	return PALETTE_ONLY_REAPPLY_REASONS[reason] == true
		or (type(reason) == "string" and reason:match("%-theme%-setting$") ~= nil)
end

local function GetArtworkAlpha(defaultAlpha)
	local ThemePalette = BFL:GetModule("ThemePalette")
	if ThemePalette and ThemePalette.GetArtworkAlpha then
		return ThemePalette:GetArtworkAlpha(defaultAlpha or 0)
	end
	return defaultAlpha or 0
end

local function SafeCall(fn, ...)
	if not fn then
		return
	end
	pcall(fn, ...)
end

local function IsModernFriendsUIActive()
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	return FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() == true
end

local function SkinFrameByName(engine, name, variant)
	local frame = _G[name]
	if frame then
		engine:SkinFrame(frame, variant or "panel", { stripTextures = true, textureAlpha = GetArtworkAlpha(0.08) })
		engine:SkinTree(frame, 6)
	end
end

local function GetFrameName(frame)
	return (frame and frame.GetName and frame:GetName()) or ""
end

local function GetScrollFrameScrollBar(scrollFrame)
	if not scrollFrame then
		return nil
	end
	if scrollFrame.ScrollBar then
		return scrollFrame.ScrollBar
	end

	local frameName = GetFrameName(scrollFrame)
	if frameName ~= "" then
		return _G[frameName .. "ScrollBar"]
	end
end

local function FindScrollBarForFrame(scrollFrame)
	local scrollBar = GetScrollFrameScrollBar(scrollFrame)
	if scrollBar then
		return scrollBar
	end

	if not scrollFrame or not scrollFrame.GetChildren then
		return nil
	end

	for _, child in ipairs({ scrollFrame:GetChildren() }) do
		local childName = GetFrameName(child)
		local lowerName = childName ~= "" and string.lower(childName) or ""
		if lowerName:find("scrollbar") or child.ScrollUpButton or child.ScrollDownButton or (child.Back and child.Forward) then
			return child
		end
	end

	return nil
end

local function SkinBorderOnlyInset(engine, frame)
	if not engine or not frame then
		return
	end

	engine:SkinFrame(frame, "inset", { stripTextures = true, textureAlpha = 0 })
	if engine.colors and frame.BFL_DarkBackdrop then
		engine:StyleBackdrop(frame, engine.colors.borderNone, engine.colors.borderSoft)
	end
end

local function SkinField(engine, parent, key, variant)
	if parent and parent[key] then
		engine:SkinFrame(parent[key], variant or "panel", { stripTextures = true, textureAlpha = GetArtworkAlpha(0.10) })
		engine:SkinTree(parent[key], 5)
	end
end

local HideFrameChrome

local function HideFieldChrome(engine, parent, key)
	local frame = parent and parent[key]
	if not frame then
		return
	end

	HideFrameChrome(engine, frame, 2)
end

HideFrameChrome = function(engine, frame, textureDepth)
	if not engine or not frame then
		return
	end

	engine:DampenFrameTextures(frame, 0, textureDepth or 0)
	engine:DampenKnownArtwork(frame, 0)
	engine:DampenNineSlice(frame, 0)
	if frame.BFL_DarkBackdrop then
		frame.BFL_DarkBackdrop:Hide()
	end
end

local function SkinTabListScrollBar(engine, scrollBox, scrollBar, opts)
	if not engine or not scrollBox or not scrollBar then
		return
	end

	opts = opts or {}
	scrollBar.BFL_DarkWideScrollbar = true
	engine:SetFramePoints(scrollBar, {
		{ "TOPLEFT", scrollBox, "TOPRIGHT", opts.scrollTopX or 0, opts.scrollTopY or 0 },
		{ "BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", opts.scrollBottomX or 0, opts.scrollBottomY or 0 },
	})
	engine:SkinScrollBar(scrollBar)
end

local function RefreshScrollBarSteppers(engine, scrollBar)
	if not engine or not scrollBar then
		return
	end

	engine:RefreshScrollBarSteppers(scrollBar)
	if C_Timer and C_Timer.After then
		C_Timer.After(0, function()
			local delayedEngine = GetEngine()
			if delayedEngine and delayedEngine:IsActive() then
				delayedEngine:RefreshScrollBarSteppers(scrollBar)
			end
		end)
		C_Timer.After(0.05, function()
			local delayedEngine = GetEngine()
			if delayedEngine and delayedEngine:IsActive() then
				delayedEngine:RefreshScrollBarSteppers(scrollBar)
			end
		end)
	end
end

local function SkinButtonField(engine, parent, key)
	if parent and parent[key] then
		engine:SkinButton(parent[key], { action = true })
	end
end

local function SkinColumnHeaderField(engine, parent, key)
	if parent and parent[key] then
		engine:SkinButton(parent[key], { insets = { left = 0, right = 0, top = 0, bottom = 0 }, keepFontColor = true })
	end
end

local function SetObjectShown(engine, owner, object, shown)
	if not object then
		return
	end
	if engine and engine.SetObjectShown then
		engine:SetObjectShown(owner, object, shown)
	elseif object.SetShown then
		object:SetShown(shown == true)
	elseif shown and object.Show then
		object:Show()
	elseif not shown and object.Hide then
		object:Hide()
	end
end

local function HideClassicPortraitObject(engine, owner, object)
	if not object then
		return
	end
	if engine and engine.DampenFrameTextures and object.GetChildren then
		engine:DampenFrameTextures(object, 0, 4)
	end
	if object.SetTexture and engine and engine.SetTextureAlpha then
		engine:SetTextureAlpha(owner, object, 0)
	elseif object.SetAlpha then
		object:SetAlpha(0)
	end
	if object.SetShown or object.Hide then
		SetObjectShown(engine, owner, object, false)
	end
	if object.GetRegions and engine and engine.SetTextureAlpha then
		for _, region in ipairs({ object:GetRegions() }) do
			if region and region.SetAlpha then
				engine:SetTextureAlpha(object, region, 0)
			end
		end
	end
end

local function AddPortraitCandidate(objects, object)
	if object then
		objects[#objects + 1] = object
	end
end

local function HideClassicPortraitTexture(engine, frame, portraitButton)
	if not BFL.IsClassic then
		return false
	end

	if frame then
		local frameName = frame.GetName and frame:GetName()
		local objects = {}
		AddPortraitCandidate(objects, frame.PortraitIcon)
		AddPortraitCandidate(objects, frame.PortraitMask)
		AddPortraitCandidate(objects, frame.PortraitFrame)
		AddPortraitCandidate(objects, frame.PortraitContainer)
		AddPortraitCandidate(objects, frame.Portrait)
		AddPortraitCandidate(objects, frame.portrait)
		AddPortraitCandidate(objects, frame.CircleMask)
		AddPortraitCandidate(objects, frame.TopLeftCorner)
		AddPortraitCandidate(objects, frame.TopBorder)
		AddPortraitCandidate(objects, frame.LeftBorder)
		AddPortraitCandidate(objects, frame.BFL_SimpleModeTopLeftCorner)
		AddPortraitCandidate(objects, frame.PortraitOverlay)
		AddPortraitCandidate(objects, frameName and _G[frameName .. "Portrait"])
		AddPortraitCandidate(objects, frameName and _G[frameName .. "PortraitFrame"])
		AddPortraitCandidate(objects, frameName and _G[frameName .. "CircleMask"])
		AddPortraitCandidate(objects, frameName and _G[frameName .. "TopLeftCorner"])
		AddPortraitCandidate(objects, frameName and _G[frameName .. "TopBorder"])
		AddPortraitCandidate(objects, frameName and _G[frameName .. "LeftBorder"])
		AddPortraitCandidate(objects, frameName and _G[frameName .. "BFL_SimpleModeTopLeftCorner"])
		AddPortraitCandidate(objects, frameName and _G[frameName .. "PortraitOverlay"])
		AddPortraitCandidate(objects, _G.BetterFriendsFramePortraitFrame)
		AddPortraitCandidate(objects, _G.BetterFriendsFramePortrait)
		AddPortraitCandidate(objects, _G.BetterFriendsFrameTopLeftCorner)
		AddPortraitCandidate(objects, _G.BetterFriendsFrameTopBorder)
		AddPortraitCandidate(objects, _G.BetterFriendsFrameLeftBorder)
		AddPortraitCandidate(objects, _G.BetterFriendsFrameBFL_SimpleModeTopLeftCorner)
		for _, object in ipairs(objects) do
			if object ~= portraitButton then
				HideClassicPortraitObject(engine, frame, object)
			end
		end
	end
	return true
end

local function ScheduleClassicPortraitHide(engine, frame)
	if not (BFL.IsClassic and frame and C_Timer and C_Timer.After) then
		return
	end

	local function HideDelayed()
		local delayedEngine = GetEngine()
		if delayedEngine and delayedEngine.IsActive and delayedEngine:IsActive() then
			HideClassicPortraitTexture(delayedEngine, frame, frame.PortraitButton)
		end
	end

	C_Timer.After(0, HideDelayed)
	C_Timer.After(0.1, HideDelayed)
	C_Timer.After(0.25, HideDelayed)
end

local function RestoreRaidTexture(engine, owner, texture)
	if not (BFL.IsClassic and engine and owner and texture) then
		return
	end
	if texture.SetAlpha then
		engine:SetTextureAlpha(owner, texture, 1)
	end
	if texture.SetVertexColor then
		engine:SetTextureVertexColor(owner, texture, 1, 1, 1, 1)
	end
end

local function RestoreClassicRaidRoleIcons(engine, raid)
	if not (BFL.IsClassic and engine and raid) then
		return
	end

	local control = raid.ControlPanel
	local roleSummary = control and control.RoleSummary
	if roleSummary then
		RestoreRaidTexture(engine, roleSummary, roleSummary.TankIcon)
		RestoreRaidTexture(engine, roleSummary, roleSummary.HealerIcon)
		RestoreRaidTexture(engine, roleSummary, roleSummary.DamagerIcon)
	end

	local groupsContainer = raid.GroupsInset and raid.GroupsInset.GroupsContainer
	if not groupsContainer then
		return
	end

	for groupIndex = 1, 8 do
		local group = groupsContainer["Group" .. groupIndex]
		if group then
			for slotIndex = 1, 5 do
				local slot = group["Slot" .. slotIndex]
				if slot then
					RestoreRaidTexture(engine, slot, slot.RoleIcon)
					RestoreRaidTexture(engine, slot, slot.MainTankIcon)
					RestoreRaidTexture(engine, slot, slot.MainAssistIcon)
					RestoreRaidTexture(engine, slot, slot.MasterLooterIcon)
				end
			end
		end
	end
end

local function SkinDropdownField(engine, parent, key)
	if parent and parent[key] then
		engine:SkinDropdown(parent[key])
	end
end

local function SkinEditBoxField(engine, parent, key)
	if parent and parent[key] then
		engine:SkinEditBox(parent[key])
	end
end

local function SkinSettingsNavigation(engine, frame)
	local list = frame and frame.CategoryList
	if not list or not list.GetChildren then
		return
	end

	for _, child in ipairs({ list:GetChildren() }) do
		if child and (child.selectedTex or child.id) then
			engine:SkinNavigationButton(child)
		end
	end
end

local function SkinFontString(engine, owner, fontString, r, g, b, a)
	if engine and fontString then
		engine:SetFontColor(owner or fontString, fontString, r, g, b, a or 1)
	end
end

local function SkinFontStringFields(engine, owner, fields, r, g, b, a)
	if not owner or not fields then
		return
	end

	for _, key in ipairs(fields) do
		SkinFontString(engine, owner, owner[key], r, g, b, a)
	end
end

local function SkinNoteCleanupRows(engine, rows)
	if not engine or type(rows) ~= "table" then
		return
	end

	for _, row in ipairs(rows) do
		if row then
			SkinFontStringFields(engine, row, {
				"accountName",
				"battleTag",
				"noteText",
				"backedUpNote",
				"currentNote",
			}, 0.92, 0.92, 0.92, 1)
			if row.cleanedInput then
				engine:SkinEditBox(row.cleanedInput)
			end
		end
	end
end

function DarkTheme:Initialize()
	if BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme() then
		self:InstallHooks()
	end
	BFL:OnDemandAddOnLoaded(function()
		if self.hooksInstalled then
			self:InstallWindowHooks()
		end
	end)
end

function DarkTheme:OnPlayerLogin()
	if BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme() then
		self:Apply("player-login")
	end
end

function DarkTheme:Apply(reason)
	local engine = GetEngine()
	if not engine then
		return
	end

	local needsFullPass = engine:Activate(BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or "dark")
	self.applied = true
	self:InstallHooks()
	-- Theme tuning only changes semantic palette tokens. Existing controls are
	-- repainted by SkinEngine's dependency graph, so avoid rediscovering and
	-- reskinning the complete known frame tree for every slider/color update.
	if not needsFullPass and IsPaletteOnlyReapply(reason) then
		return
	end
	self:ClearMainFrameSkinKeys()
	self:SkinKnownFrames(reason)
end

function DarkTheme:Remove(reason)
	local engine = GetEngine()
	if not engine then
		self.applied = nil
		return
	end

	if not self.applied and engine.active ~= true and not next(engine.registry or {}) then
		return
	end

	self.applied = nil
	self.mainTabsSkinPending = nil
	self.visibleMainContentRefreshPending = nil
	self.visibleMainContentRefreshBottomTab = nil
	self.visibleMainContentRefreshTopTab = nil
	engine:Deactivate()
	self:ClearMainFrameSkinKeys()
end

function DarkTheme:SkinKnownFrames(reason)
	local engine = GetEngine()
	if not engine or not engine:IsActive() then
		return
	end

	self:SkinMainFrame(engine)
	local msuf = engine.activeTheme == "msuf" and BFL:GetModule("MSUFSkin")
	if msuf and _G.BetterFriendsFrame then msuf:RefreshMainWindow(_G.BetterFriendsFrame) end
	self:SkinSettingsFrame(engine)
	self:SkinAuxiliaryFrames(engine)

	if _G.BFL_Tooltip then
		engine:SkinTooltip(_G.BFL_Tooltip)
	end
end

function DarkTheme:LayoutSettingsContentChrome(engine, frame)
	if not engine or not frame or not frame.MainInset or not frame.ContentScrollFrame then
		return
	end
	-- The redesigned settings place the scroll frame beside or below the preview.
	if not frame:IsShown() or BFL:IsOnDemandAddOnAvailable(BFL.OPTIONS_ADDON) then return end

	local scrollFrame = frame.ContentScrollFrame
	local scrollBar = GetScrollFrameScrollBar(scrollFrame)
	engine:SetFramePoints(scrollFrame, {
		{ "TOPLEFT", frame.MainInset, "TOPLEFT", 8, -5 },
		{ "BOTTOMRIGHT", frame.MainInset, "BOTTOMRIGHT", -SETTINGS_SCROLLBAR_RESERVE, 1 },
	})

	if scrollBar then
		scrollBar.BFL_DarkWideScrollbar = true
		engine:SetFramePoints(scrollBar, {
			{
				"TOPRIGHT",
				frame.MainInset,
				"TOPRIGHT",
				SETTINGS_SCROLLBAR_RIGHT_OFFSET_X,
				SETTINGS_SCROLLBAR_TRACK_TOP_OFFSET_Y,
			},
			{
				"BOTTOMRIGHT",
				frame.MainInset,
				"BOTTOMRIGHT",
				SETTINGS_SCROLLBAR_RIGHT_OFFSET_X,
				SETTINGS_SCROLLBAR_TRACK_BOTTOM_OFFSET_Y,
			},
		})
		engine:SkinScrollBar(scrollBar)
		engine:SetFramePoints(scrollBar, {
			{
				"TOPRIGHT",
				frame.MainInset,
				"TOPRIGHT",
				SETTINGS_SCROLLBAR_RIGHT_OFFSET_X,
				SETTINGS_SCROLLBAR_TRACK_TOP_OFFSET_Y,
			},
			{
				"BOTTOMRIGHT",
				frame.MainInset,
				"BOTTOMRIGHT",
				SETTINGS_SCROLLBAR_RIGHT_OFFSET_X,
				SETTINGS_SCROLLBAR_TRACK_BOTTOM_OFFSET_Y,
			},
		})
		local topButton = scrollBar.ScrollUpButton or scrollBar.Back
		local bottomButton = scrollBar.ScrollDownButton or scrollBar.Forward
		if topButton then
			engine:SetFramePoints(topButton, {
				{
					"TOPRIGHT",
					frame.MainInset,
					"TOPRIGHT",
					SETTINGS_SCROLLBAR_RIGHT_OFFSET_X,
					SETTINGS_SCROLLBAR_BUTTON_TOP_OFFSET_Y,
				},
			})
		end
		if bottomButton then
			engine:SetFramePoints(bottomButton, {
				{
					"BOTTOMRIGHT",
					frame.MainInset,
					"BOTTOMRIGHT",
					SETTINGS_SCROLLBAR_RIGHT_OFFSET_X,
					SETTINGS_SCROLLBAR_BUTTON_BOTTOM_OFFSET_Y,
				},
			})
		end
		RefreshScrollBarSteppers(engine, scrollBar)
	end
end

function DarkTheme:SkinHelpFrame(engine)
	local frame = _G.BetterFriendlistHelpFrame
	if not frame then
		return
	end

	engine:SkinFrame(frame, "popup", { stripTextures = true, textureAlpha = GetArtworkAlpha(0.08) })
	HideFieldChrome(engine, frame, "Inset")
	if frame.ScrollFrame then
		SkinBorderOnlyInset(engine, frame.ScrollFrame)
		local scrollBar = frame.ScrollBar or GetScrollFrameScrollBar(frame.ScrollFrame)
		if scrollBar then
			SkinTabListScrollBar(engine, frame.ScrollFrame, scrollBar, {
				scrollTopY = HELP_SCROLLBAR_TOP_OFFSET_Y,
				scrollBottomY = HELP_SCROLLBAR_BOTTOM_OFFSET_Y,
			})
			RefreshScrollBarSteppers(engine, scrollBar)
		end
	end
	engine:SkinTree(frame, 6)
	HideFieldChrome(engine, frame, "Inset")
	if frame.ScrollFrame then
		SkinBorderOnlyInset(engine, frame.ScrollFrame)
	end
end

local function SkinModernButton(engine, button, primary)
	if not (engine and button) then
		return
	end
	-- Modern controls own their exact frame height.  The shared Legacy button
	-- skin intentionally draws one pixel inside the top and bottom edges, which
	-- makes a 29 px Refresh/header button look shorter than the adjacent 29 px
	-- SearchBox or dropdown.  Use the full Modern control bounds instead.
	engine:SkinButton(button, { insets = MODERN_BUTTON_INSETS, action = true, primary = primary })
	if engine.IsMSUFControl and engine:IsMSUFControl(button) then return end
	-- Retail's SharedButtonTemplate is a ThreeSlice button with Left, Center
	-- and Right textures. The shared Legacy skinner also supports the older
	-- Left/Middle/Right shape, but must not leave the Modern Center artwork
	-- visible underneath its flat themed backdrop.
	if engine.DampenNamedTextures then
		engine:DampenNamedTextures(button, 0, { "Left", "Center", "Middle", "Right" })
	end
end

local function SkinModernButtonField(engine, parent, key, primary)
	if parent and parent[key] then
		SkinModernButton(engine, parent[key], primary)
	end
end

local function SkinSettingsPreviewHeader(self, engine, header)
	if header and header:IsShown() then
		SkinEditBoxField(engine, header, "search")
		if header.native and header.native:IsShown() then
			self:SkinModernFrameShell(engine, header.native)
			SkinDropdownField(engine, header, "filter")
			SkinDropdownField(engine, header, "sort")
			SkinDropdownField(engine, header, "StatusDropdown")
			SkinModernButtonField(engine, header.battleNet, "MenuButton")
		else
			SkinField(engine, header, "tag", "inset")
		end
	end
end

local function SkinSettingsPreviewScene(engine, scene)
	if not (scene and scene:IsShown()) then return end
	for index, column in ipairs(scene.columns or {}) do
		if engine:IsDropdownControl(column) then
			engine:SkinDropdown(column)
		else
			SkinColumnHeaderField(engine, scene.columns, index)
		end
	end
	if scene.group then engine:SkinFrame(scene.group, "inset") end
end

function DarkTheme:SkinModernFrameShell(engine, frame)
	-- Settings previews and the main window share this native-frame backdrop.
	engine:SkinFrame(frame, "main", { stripTextures = true, textureAlpha = 0, decorAlpha = 0 })
	engine:StripButtonFrameArtwork(frame, 0)
end

function DarkTheme:SkinSettingsComparison(engine, review)
	local picker, editor = review.comparisonPicker, review.comparisonEditor
	if picker and picker:IsShown() then engine:SkinControl(picker) end
	if editor and editor:IsShown() then engine:SkinControl(editor) end
	for _, lane in ipairs(review.comparisonLanes or {}) do
		if lane:IsShown() then
			for _, row in ipairs(lane.widgets) do
				if row:IsShown() then engine:SkinRow(row) end
			end
			SkinSettingsPreviewHeader(self, engine, lane.headerSample)
			for _, scene in pairs(lane.socialSamples or {}) do SkinSettingsPreviewScene(engine, scene) end
		end
	end
end

function DarkTheme:SkinSettingsPreview(engine, review)
	local shell = review.previewShell
	if shell:IsShown() then
		if shell.BFL_PreviewWindowBorder then
			self:SkinModernFrameShell(engine, shell)
		else
			engine:SkinFrame(shell, "inset", { stripTextures = true, textureAlpha = 0 })
		end
	end
	local rows = review.sampleViewport
	if rows and rows:IsShown() then
		engine:SkinScrollBar(rows.ScrollBar)
		for _, row in ipairs(review.sampleWidgets) do
			if row:IsShown() then engine:SkinRow(row) end
		end
	end
	SkinSettingsPreviewHeader(self, engine, review.headerSample)

	local tabs = review.preview.legacyTabFonts
	if tabs and tabs:IsShown() then
		engine:SkinTab(tabs.selected)
		engine:SkinTab(tabs.other)
	end
	SkinSettingsPreviewScene(engine, (review.preview.socialSamples or {})[review.sample])
end

function DarkTheme:SkinSettingsWindowChrome(engine, frame)
	engine:SkinFrame(frame, "main", { stripTextures = true, textureAlpha = GetArtworkAlpha(0.08) })
end

function DarkTheme:SkinSettingsFrame(engine)
	local frame = _G.BetterFriendlistSettingsFrame
	if not frame then
		return
	end
	local review = BFL:GetModule("LegacySettingsReview")
	local sidebar = review and review.sidebar
	if self.settingsSkinVersion == engine.activationVersion and self.settingsSkinSidebar == sidebar then
		return
	end
	self.settingsSkinVersion = engine.activationVersion
	self.settingsSkinSidebar = sidebar

	self:SkinSettingsWindowChrome(engine, frame)
	SkinField(engine, frame, "MainInset", "inset")
	SkinField(engine, frame, "CategoryList", "panel")
	SkinField(engine, frame, "ButtonSeparator", "panel")
	self:LayoutSettingsContentChrome(engine, frame)
	engine:SkinTree(frame, 7, nil, true)
	self:LayoutSettingsContentChrome(engine, frame)
	SkinSettingsNavigation(engine, frame)
end

function DarkTheme:SkinNoteCleanupFrame(engine, frame)
	if not engine or not engine:IsActive() or not frame then
		return
	end

	local colors = engine.colors or {}

	engine:SkinFrame(frame, "popup", { stripTextures = true, textureAlpha = GetArtworkAlpha(0.04) })
	engine:StripButtonFrameArtwork(frame)
	HideFieldChrome(engine, frame, "Inset")

	SkinFontString(engine, frame, frame.descText, 0.92, 0.92, 0.92, 1)
	SkinFontString(engine, frame, frame.countLabel, 0.92, 0.92, 0.92, 1)

	if frame.searchBox then
		engine:SkinEditBox(frame.searchBox)
		SkinFontString(engine, frame.searchBox, frame.searchBox.Instructions, 0.52, 0.52, 0.54, 1)
	end

	for _, key in ipairs({
		"applyButton",
		"viewBackupButton",
		"backupButton",
		"restoreButton",
	}) do
		SkinButtonField(engine, frame, key)
	end

	if frame.headerBar then
		engine:SkinFrame(frame.headerBar, "panel", {
			insets = { left = 0, right = 0, top = 0, bottom = 0 },
		})
		if frame.headerBar.bg then
			engine:SetTextureAlpha(frame.headerBar, frame.headerBar.bg, 0)
		end
		if colors.controlDown and colors.borderNone then
			engine:StyleBackdrop(frame.headerBar, colors.controlDown, colors.borderNone)
		end
	end

	if frame.headerLabels then
		local accent = colors.gold or { 1, 0.82, 0, 1 }
		for _, label in ipairs(frame.headerLabels) do
			SkinFontString(engine, frame.headerBar or frame, label, accent[1], accent[2], accent[3], accent[4])
		end
	end

	if frame.scrollFrame then
		SkinBorderOnlyInset(engine, frame.scrollFrame)
		local scrollBar = FindScrollBarForFrame(frame.scrollFrame)
		if scrollBar then
			scrollBar.BFL_DarkWideScrollbar = true
			SkinTabListScrollBar(engine, frame.scrollFrame, scrollBar, {
				scrollTopX = 1,
				scrollBottomX = 1,
			})
			RefreshScrollBarSteppers(engine, scrollBar)
		end
	end

	engine:SkinTree(frame, 7)
	HideFieldChrome(engine, frame, "Inset")
	SkinNoteCleanupRows(engine, frame.rowFrames)

	for _, key in ipairs({
		"applyButton",
		"viewBackupButton",
		"backupButton",
		"restoreButton",
	}) do
		SkinButtonField(engine, frame, key)
	end
end

function DarkTheme:SkinAuxiliaryFrames(engine)
	for _, frameInfo in ipairs({
		{ "BetterFriendlistExportFrame", "popup" },
		{ "BetterFriendlistImportFrame", "popup" },
		{ "BetterFriendlistFilterSortEditorFrame", "popup" },
		{ "BetterFriendlistRaidToolsFrame", "popup" },
		{ "BetterSavedInstancesFrame", "popup" },
		{ "BFL_GuildMemberInfoPanel", "popup" },
		{ "FriendsFriendsFrame", "popup" },
	}) do
		SkinFrameByName(engine, frameInfo[1], frameInfo[2])
	end
	self:SkinNoteCleanupFrame(engine, _G.BetterFriendlistNoteCleanupWizard)
	self:SkinNoteCleanupFrame(engine, _G.BetterFriendlistNoteBackupViewer)
	self:SkinHelpFrame(engine)
end

function DarkTheme:SkinCreatedFrame(frame)
	local engine = GetEngine()
	if not engine or not engine:IsActive() or not frame then
		return
	end

	local frameName = GetFrameName(frame)
	if frameName == "BetterFriendlistNoteCleanupWizard" or frameName == "BetterFriendlistNoteBackupViewer" then
		self:SkinNoteCleanupFrame(engine, frame)
		return
	end

	engine:SkinFrame(frame, "popup", { stripTextures = true, textureAlpha = GetArtworkAlpha(0.08) })
	engine:SkinTree(frame, 7, nil, true)
end

function DarkTheme:SkinSettingsFrameDeferred()
	local engine = GetEngine()
	if engine and engine:IsActive() then
		-- Finish the page before it can render a frame with native artwork.
		self:SkinSettingsFrame(engine)
		for control in pairs(self.pendingSettingsControls or {}) do
			self:SkinSettingsControl(engine, control)
		end
		local review = BFL:GetModule("LegacySettingsReview")
		for _, control in ipairs(review and review.active and review.controlRows or {}) do
			self:SkinSettingsControl(engine, control)
		end
	end

	if C_Timer and C_Timer.After then
		if self.settingsSkinPending then
			return
		end
		self.settingsSkinPending = true
		C_Timer.After(0, function()
			self.settingsSkinPending = nil
			local delayedEngine = GetEngine()
			if delayedEngine and delayedEngine:IsActive() then
				self:SkinSettingsFrame(delayedEngine)
				local review = BFL:GetModule("LegacySettingsReview")
				for _, control in ipairs(review and review.active and review.controlRows or {}) do
					self:SkinSettingsControl(delayedEngine, control)
				end
			end
		end)
	end
end

function DarkTheme:SkinSettingsControl(engine, control)
	local version = engine.activationVersion or 0
	if control.BFL_SettingsSkinVersion == version then return end
	engine:SkinControl(control)
	control.BFL_SettingsSkinVersion = version
end

function DarkTheme:WrapModuleMethod(moduleName, methodName, after)
	local module = BFL:GetModule(moduleName)
	if not module or type(module[methodName]) ~= "function" then
		return
	end

	local hookKey = "BFL_DarkHook_" .. methodName
	if module[hookKey] then
		return
	end
	module[hookKey] = true

	local original = module[methodName]
	module[methodName] = function(moduleSelf, ...)
		local r1, r2, r3, r4 = original(moduleSelf, ...)
		local engine = GetEngine()
		if engine and engine:IsActive() then
			after(moduleSelf, r1, r2, r3, r4, ...)
		end
		return r1, r2, r3, r4
	end
end

function DarkTheme:RefreshUpdatedFriendRow(button)
	local engine = GetEngine()
	if engine then
		self.friendListRowUpdateCounter = (self.friendListRowUpdateCounter or 0) + 1
		engine:RefreshRow(button)
	end
end

function DarkTheme:WrapFriendsListRenderMethod(methodName)
	local module = BFL:GetModule("FriendsList")
	if not module or type(module[methodName]) ~= "function" then
		return
	end

	local hookKey = "BFL_DarkHook_" .. methodName
	if module[hookKey] then
		return
	end
	module[hookKey] = true

	local original = module[methodName]
	module[methodName] = function(moduleSelf, ...)
		local rowUpdateCounter = self.friendListRowUpdateCounter or 0
		local r1, r2, r3, r4 = original(moduleSelf, ...)
		local engine = GetEngine()
		if engine and engine:IsActive() and (methodName ~= "RenderDisplay" or r1 ~= true)
			and (self.friendListRowUpdateCounter or 0) == rowUpdateCounter then
			self:RefreshFriendsListRows(engine)
		end
		return r1, r2, r3, r4
	end
end

function DarkTheme:InstallNoteCleanupWizardHooks()
	local wizard = BFL.NoteCleanupWizard
	if not wizard or wizard.BFL_DarkHooksInstalled then
		return
	end

	wizard.BFL_DarkHooksInstalled = true

	local function Wrap(methodName, after)
		local original = wizard[methodName]
		if type(original) ~= "function" then
			return
		end

		wizard[methodName] = function(wizardSelf, ...)
			local r1, r2, r3, r4 = original(wizardSelf, ...)
			if BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme() then
				SafeCall(after, r1, r2, r3, r4)
			end
			return r1, r2, r3, r4
		end
	end

	Wrap("CreateWizardFrame", function(frame)
		local engine = GetEngine()
		self:SkinNoteCleanupFrame(engine, frame or _G.BetterFriendlistNoteCleanupWizard)
	end)
	Wrap("CreateBackupViewerFrame", function(frame)
		local engine = GetEngine()
		self:SkinNoteCleanupFrame(engine, frame or _G.BetterFriendlistNoteBackupViewer)
	end)
	Wrap("RefreshRows", function()
		local engine = GetEngine()
		local frame = _G.BetterFriendlistNoteCleanupWizard
		if engine and engine:IsActive() and frame then
			SkinNoteCleanupRows(engine, frame.rowFrames)
		end
	end)
	Wrap("RefreshBackupRows", function()
		local engine = GetEngine()
		local frame = _G.BetterFriendlistNoteBackupViewer
		if engine and engine:IsActive() and frame then
			SkinNoteCleanupRows(engine, frame.rowFrames)
		end
	end)
	Wrap("Show", function()
		local engine = GetEngine()
		self:SkinNoteCleanupFrame(engine, _G.BetterFriendlistNoteCleanupWizard)
	end)
	Wrap("ShowBackupViewer", function()
		local engine = GetEngine()
		self:SkinNoteCleanupFrame(engine, _G.BetterFriendlistNoteBackupViewer)
	end)
end

function DarkTheme:InstallSettingsComponentHooks()
	local Components = BFL.SettingsComponents
	if not Components then return end
	-- Advanced controls arrive with the Settings companion.
	Components.BFL_DarkComponentsHooked = Components.BFL_DarkComponentsHooked or {}
	local engineGetter = GetEngine

	local function Wrap(methodName)
		local original = Components[methodName]
		if type(original) ~= "function" or Components.BFL_DarkComponentsHooked[methodName] then return end
		Components.BFL_DarkComponentsHooked[methodName] = true
		Components[methodName] = function(componentSelf, ...)
			local holder = original(componentSelf, ...)
			local engine = engineGetter()
			if holder and engine and engine:IsActive() then
				self.pendingSettingsControls = self.pendingSettingsControls or {}
				self.pendingSettingsControls[holder] = true
				if not self.settingsControlsPending then
					self.settingsControlsPending = true
					C_Timer.After(0, function()
						self.settingsControlsPending = nil
						local pending = self.pendingSettingsControls
						self.pendingSettingsControls = nil
						local delayedEngine = engineGetter()
						if delayedEngine and delayedEngine:IsActive() then
							for control in pairs(pending) do self:SkinSettingsControl(delayedEngine, control) end
						end
					end)
				end
			end
			return holder
		end
	end

	Wrap("CreateHeader")
	Wrap("CreateCheckbox")
	Wrap("CreateDoubleCheckbox")
	Wrap("CreateCheckboxDropdown")
	Wrap("CreateDropdown")
	Wrap("CreateColorPicker")
	Wrap("CreateSlider")
	Wrap("CreateSliderWithColorPicker")
	Wrap("CreateInput")
	Wrap("CreateButton")
	Wrap("CreateButtonRow")
	Wrap("CreateListItem")
end

function DarkTheme:InstallHooks()
	if self.hooksInstalled then
		self:InstallSettingsComponentHooks()
		self:InstallWindowHooks()
		self:InstallGlobalTabHooks()
		return
	end
	self.hooksInstalled = true

	self:InstallSettingsComponentHooks()
	self:InstallWindowHooks()
	self:InstallGlobalTabHooks()

	if not self.portraitVisibilityHooked and hooksecurefunc and type(BFL.UpdatePortraitVisibility) == "function" then
		self.portraitVisibilityHooked = true
		hooksecurefunc(BFL, "UpdatePortraitVisibility", function()
			local engine = GetEngine()
			local frame = _G.BetterFriendsFrame
			if engine and frame and engine:IsActive() then
				self:RefreshPortraitArtwork(engine, frame)
				engine:StripButtonFrameArtwork(frame)
				ScheduleClassicPortraitHide(engine, frame)
			end
		end)
	end

	self:WrapModuleMethod("FriendsList", "UpdateFriendButton", function(_, _, _, _, _, button)
		self:RefreshUpdatedFriendRow(button)
	end)
	self:WrapModuleMethod("FriendsList", "UpdateGroupHeaderButton", function(_, _, _, _, _, button)
		self:RefreshUpdatedFriendRow(button)
	end)
	self:WrapModuleMethod("FriendsList", "UpdateInviteHeaderButton", function(_, _, _, _, _, button)
		self:RefreshUpdatedFriendRow(button)
	end)
	self:WrapModuleMethod("FriendsList", "UpdateInviteButton", function(_, _, _, _, _, button)
		self:RefreshUpdatedFriendRow(button)
	end)
	self:WrapModuleMethod("FriendsList", "UpdateSearchBoxState", function()
		if BFL.IsClassic then
			local engine = GetEngine()
			local frame = _G.BetterFriendsFrame
			if engine and frame then
				self:RefreshMainFrameControls(engine, frame)
			end
		end
	end)
	self:WrapFriendsListRenderMethod("RenderDisplay")
	self:WrapFriendsListRenderMethod("RenderClassicButtons")

	for _, methodName in ipairs({
		"UpdateMemberButton",
		"UpdateMemberButtons",
		"UpdateRoleSummary",
	}) do
		self:WrapModuleMethod("RaidFrame", methodName, function()
			if BFL.IsClassic then
				local engine = GetEngine()
				local frame = _G.BetterFriendsFrame
				if engine and frame and frame.RaidFrame then
					RestoreClassicRaidRoleIcons(engine, frame.RaidFrame)
				end
			end
		end)
	end

	self:WrapModuleMethod("RecentAllies", "OnLoad", function()
		local engine = GetEngine()
		if engine then
			self:SkinRecentAlliesFrame(engine)
		end
	end)
	self:WrapModuleMethod("RecentAllies", "Refresh", function()
		local engine = GetEngine()
		if engine then
			self:SkinRecentAlliesFrame(engine)
		end
	end)
	self:WrapModuleMethod("RecentAllies", "InitializeEntry", function(_, _, _, _, _, button)
		local engine = GetEngine()
		if engine then
			engine:RefreshRow(button)
			if not IsModernFriendsUIActive() then engine:SkinTree(button, 2) end
		end
	end)

	self:WrapModuleMethod("RAF", "OnLoad", function()
		local engine = GetEngine()
		if engine then
			self:SkinRAFFrame(engine)
		end
	end)
	self:WrapModuleMethod("RAF", "UpdateRecruitList", function()
		local engine = GetEngine()
		if engine then
			self:SkinRAFFrame(engine)
		end
	end)
	self:WrapModuleMethod("RAF", "RenderClassicRAFButtons", function()
		local engine = GetEngine()
		if engine then
			self:SkinRAFFrame(engine)
		end
	end)
	self:WrapModuleMethod("RAF", "RecruitListButton_Init", function(_, _, _, _, _, button)
		local engine = GetEngine()
		if engine then
			engine:SkinRow(button)
			engine:SkinTree(button, 2)
		end
	end)

	self:WrapModuleMethod("WhoFrame", "Update", function()
		local engine = GetEngine()
		if engine then
			self:SkinWhoFrame(engine)
		end
	end)
	self:WrapModuleMethod("WhoFrame", "UpdateResponsiveLayout", function()
		local engine = GetEngine()
		if engine then
			self:SkinWhoFrame(engine)
		end
	end)
	self:WrapModuleMethod("WhoFrame", "CreateSearchBuilder", function()
		local engine = GetEngine()
		if engine then
			self:SkinWhoFrame(engine)
		end
	end)
	self:WrapModuleMethod("WhoFrame", "ToggleSearchBuilder", function()
		local engine = GetEngine()
		if engine then
			self:SkinWhoFrame(engine)
		end
	end)
	self:WrapModuleMethod("WhoFrame", "SetBuilderDocked", function()
		local engine = GetEngine()
		if engine then
			self:SkinWhoFrame(engine)
		end
	end)

	for _, methodName in ipairs({
		"Initialize",
		"InitializeClassicQuickJoin",
		"Update",
	}) do
		self:WrapModuleMethod("QuickJoin", methodName, function()
			local engine = GetEngine()
			if engine then
				self:SkinQuickJoin(engine)
			end
		end)
	end

	self:WrapModuleMethod("Settings", "CreateExportFrame", function(_, frame)
		self:SkinCreatedFrame(frame or _G.BetterFriendlistExportFrame)
	end)
	self:WrapModuleMethod("Settings", "CreateImportFrame", function(_, frame)
		self:SkinCreatedFrame(frame or _G.BetterFriendlistImportFrame)
	end)

	self:WrapModuleMethod("GuildFrame", "CreateMemberInfoPanel", function(_, frame)
		self:SkinCreatedFrame(frame or _G.BFL_GuildMemberInfoPanel)
	end)
end

-- Avoid wrapping the inert refresh methods that precede SettingsPanel.
function DarkTheme:InstallSettingsPageHooks()
	local settings = BFL:GetModule("Settings")
	if not settings or not settings.SelectCategory or settings.BFL_DarkHook_SelectCategory then return end
	self:InstallSettingsComponentHooks()
	for _, methodName in ipairs({
		"RefreshThemeTab",
		"RefreshGeneralTab",
		"RefreshFriendTabsTab",
		"RefreshFontsTab",
		"RefreshGroupsTab",
		"RefreshAdvancedTab",
		"RefreshBrokerTab",
		"RefreshFilterSortTab",
		"RefreshGlobalSyncTab",
		"RefreshStreamerTab",
		"RefreshRaidTab",
		"RefreshWhoTab",
		"RefreshCategories",
		"SelectCategory",
	}) do
		self:WrapModuleMethod("Settings", methodName, function()
			self:SkinSettingsFrameDeferred()
		end)
	end
	self:WrapModuleMethod("Settings", "EnsureFilterSortEditorPanel", function(_, frame)
		self:SkinCreatedFrame(frame or _G.BetterFriendlistFilterSortEditorFrame)
	end)
end

-- Windows ship in LoadOnDemand companions, so this also runs when one loads later.
function DarkTheme:InstallWindowHooks()
	self:InstallSettingsPageHooks()
	self:InstallNoteCleanupWizardHooks()
	self:WrapModuleMethod("RaidTools", "CreateFrame", function(_, frame)
		self:SkinCreatedFrame(frame or _G.BetterFriendlistRaidToolsFrame)
	end)
	self:WrapModuleMethod("NoteCleanupWizard", "CreateWizardFrame", function(_, frame)
		self:SkinCreatedFrame(frame or _G.BetterFriendlistNoteCleanupWizard)
	end)
	self:WrapModuleMethod("NoteCleanupWizard", "CreateBackupViewerFrame", function(_, frame)
		self:SkinCreatedFrame(frame or _G.BetterFriendlistNoteBackupViewer)
	end)
	if BFL.HelpFrame and type(BFL.HelpFrame.CreateFrame) == "function" and not BFL.HelpFrame.BFL_DarkHook_CreateFrame then
		BFL.HelpFrame.BFL_DarkHook_CreateFrame = true
		local original = BFL.HelpFrame.CreateFrame
		BFL.HelpFrame.CreateFrame = function(helpSelf, ...)
			local frame = original(helpSelf, ...)
			if BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme() then
				local engine = GetEngine()
				if engine then
					DarkTheme:SkinHelpFrame(engine)
				end
			end
			return frame
		end
	end
end

function DarkTheme:InstallGlobalTabHooks()
	if not hooksecurefunc then
		return
	end

	if not self.bottomTabHooked and type(_G.BetterFriendsFrame_ShowBottomTab) == "function" then
		self.bottomTabHooked = true
		hooksecurefunc("BetterFriendsFrame_ShowBottomTab", function(tabIndex)
			DarkTheme:RefreshVisibleMainContentDeferred(tabIndex)
		end)
	end

	if not self.topTabHooked and type(_G.BetterFriendsFrame_ShowTab) == "function" then
		self.topTabHooked = true
		hooksecurefunc("BetterFriendsFrame_ShowTab", function(tabIndex)
			DarkTheme:RefreshVisibleMainContentDeferred(1, tabIndex)
		end)
	end

	if not self.applyTabFontsHooked and type(BFL.ApplyTabFonts) == "function" then
		self.applyTabFontsHooked = true
		hooksecurefunc(BFL, "ApplyTabFonts", function()
			local cache = BFL._tabFontCache
			if cache and cache.appliedThisCall == false then
				return
			end
			DarkTheme:SkinMainTabsDeferred()
		end)
	end

	if not self.applyTabVisualStateHooked and type(BFL.ApplyTabVisualState) == "function" then
		self.applyTabVisualStateHooked = true
		hooksecurefunc(BFL, "ApplyTabVisualState", function(_, tab)
			local engine = GetEngine()
			if engine and engine:IsActive() and tab then
				engine:CenterTabText(tab)
			end
		end)
	end
end

-- Classic can create its Friends window before the companion has loaded.
-- Mainline loads the companion before creating the window.
local windowMethods = {
	"ClearMainFrameSkinKeys",
	"RefreshFriendsListRows",
	"RefreshMainFrameControls",
	"RefreshPortraitArtwork",
	"RefreshVisibleMainContentDeferred",
	"SkinIgnoreList",
	"SkinMainFrame",
	"SkinMainTabsDeferred",
	"SkinQuickJoin",
	"SkinRAFFrame",
	"SkinRecentAlliesFrame",
	"SkinWhoFrame",
}
for _, name in ipairs(windowMethods) do
	local function deferred(self, ...)
		if _G.BetterFriendsFrame and BFL:LoadDeferredViews() and self[name] ~= deferred then
			return self[name](self, ...)
		end
	end
	DarkTheme[name] = deferred
end

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.DarkTheme = function()
	return GetArtworkAlpha, GetEngine, GetScrollFrameScrollBar, HideClassicPortraitTexture, HideFieldChrome,
		HideFrameChrome, IsModernFriendsUIActive, RefreshScrollBarSteppers, RestoreClassicRaidRoleIcons,
		ScheduleClassicPortraitHide, SetObjectShown, SkinButtonField, SkinColumnHeaderField, SkinDropdownField,
		SkinEditBoxField, SkinField, SkinFrameByName, SkinModernButton, SkinModernButtonField, SkinTabListScrollBar
end

return DarkTheme
