local ADDON_NAME, BFL = ...
local FrameSettings = BFL:RegisterModule("FrameSettings", {})

-- Constants for Limits
local MIN_WIDTH = 380
local MAX_WIDTH = 800
local MIN_HEIGHT = 400
local MAX_HEIGHT = 1200
local MIN_SCALE = 0.5
local MAX_SCALE = 3.0
local TABLE_MAX_SIZE = 1600

local LEGACY_LAYOUT_KEY = "Default"
local MODERN_LAYOUT_KEY = "RetailModern"
local TABLE_LAYOUT_KEY = "RetailTable"
local SHARED_POSITION_KEY = "Shared"

local function IsMainWindowFitted(frame)
	local msuf = BFL:GetModule("MSUFSkin")
	return msuf and msuf:IsMainWindowFitted(frame)
end

function FrameSettings:PrepareMainWindowGeometry(frame)
	local msuf = BFL:GetModule("MSUFSkin")
	return not msuf or msuf:RestoreMainWindowGeometry(frame)
end

function FrameSettings:GetLayoutKey()
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.GetLayoutKey then
		return FriendsUI:GetLayoutKey()
	end
	return LEGACY_LAYOUT_KEY
end

function FrameSettings:GetSizeLimits(layoutKey)
	if (layoutKey or self:GetLayoutKey()) == TABLE_LAYOUT_KEY then
		return MIN_WIDTH, TABLE_MAX_SIZE, MIN_HEIGHT, TABLE_MAX_SIZE
	end
	return MIN_WIDTH, MAX_WIDTH, MIN_HEIGHT, MAX_HEIGHT
end

function FrameSettings:GetScaleLimits()
	return MIN_SCALE, MAX_SCALE
end

function FrameSettings:GetDefaultSize(layoutKey)
	if layoutKey == TABLE_LAYOUT_KEY then return 800, 675 end
	if layoutKey == MODERN_LAYOUT_KEY then
		return 410, 675
	end
	return self.db.defaultFrameWidth or 415, self.db.defaultFrameHeight or 570
end

function FrameSettings:EnsureLayout(layoutKey)
	if not self.db.mainFrameSize[layoutKey] then
		local width, height = self:GetDefaultSize(layoutKey)
		self.db.mainFrameSize[layoutKey] = { width = width, height = height }
	end

	-- WoW can report scaled frame dimensions with small floating-point tails
	-- (for example 549.99987792969). Legacy size controls have always operated
	-- on whole pixels, so normalize only the Legacy bucket when it is read.
	-- Retail Modern keeps its independent geometry completely untouched.
	if layoutKey == LEGACY_LAYOUT_KEY then
		local size = self.db.mainFrameSize[layoutKey]
		if type(size) == "table" then
			if type(size.width) == "number" then
				size.width = math.floor(size.width + 0.5)
			end
			if type(size.height) == "number" then
				size.height = math.floor(size.height + 0.5)
			end
		end
	end
end

function FrameSettings:MigrateSharedPosition()
	local positions = self.db.mainFramePosition
	if not positions[SHARED_POSITION_KEY] then
		local activeLayoutKey = self:GetLayoutKey()
		positions[SHARED_POSITION_KEY] = positions[activeLayoutKey]
			or positions[LEGACY_LAYOUT_KEY]
			or positions[MODERN_LAYOUT_KEY]
	end
	positions[LEGACY_LAYOUT_KEY] = nil
	positions[MODERN_LAYOUT_KEY] = nil
	positions[TABLE_LAYOUT_KEY] = nil
end

function FrameSettings:GetPositionKey()
	return SHARED_POSITION_KEY
end

function FrameSettings:Initialize()
	self.db = BetterFriendlistDB

	-- Ensure DB structures exist
	if not self.db.mainFrameSize then
		self.db.mainFrameSize = {}
	end
	if not self.db.mainFramePosition then
		self.db.mainFramePosition = {}
	end
	if not self.db.windowScale then
		self.db.windowScale = 1.0
	end
	if self.db.lockWindow == nil then
		self.db.lockWindow = false
	end

	-- Keep Legacy and Retail Modern sizes independent, but use one shared
	-- position so a style switch never moves the window to a stale location.
	self:EnsureLayout(LEGACY_LAYOUT_KEY)
	if BFL.IsRetail then
		self:EnsureLayout(MODERN_LAYOUT_KEY)
		self:EnsureLayout(TABLE_LAYOUT_KEY)
	end
	self:MigrateSharedPosition()

	-- Hook MainFrame movement to save position
	-- Fix: Ensure BFL.MainFrame is set
	if not BFL.MainFrame and _G.BetterFriendsFrame then
		BFL.MainFrame = _G.BetterFriendsFrame
	end

	if BFL.MainFrame then
		local frame = BFL.MainFrame

		self:InitializeMainWindowControls(frame)
		self:ApplySettings()

		-- Hook for saving position after drag
		frame:HookScript("OnDragStop", function()
			self:ApplyClamping()
			self:SavePosition()
		end)

		-- Also hook OnMouseUp as a backup if OnDragStop isn't reliably firing for custom frames
		frame:HookScript("OnMouseUp", function()
			if frame.isMoving then
				self:SavePosition()
			end
		end)

		-- Save position when frame is hidden (crash protection: ensures position is
		-- persisted in SavedVariables before logout/reload writes them to disk)
		frame:HookScript("OnHide", function()
			self:StopMainWindowResize(frame)
			self:SavePosition()
		end)

		-- Re-apply saved position when frame is shown (protection against external
		-- addons like ElvUI/MoveAnything overriding SetPoint outside of our control)
		frame:HookScript("OnShow", function()
			if not (self.db.useUIPanelSystem and not InCombatLockdown()) then
				self:ApplyPosition()
			end
			self:RefreshMainWindowControls(frame)
			self:ApplyClamping()
			BFL.FontManager:RefreshWindowFonts()
		end)
	end
end

function FrameSettings:OnPlayerLogin()
	local function RefreshScale()
		self:QueueScaleRefresh(false, true)
	end

	BFL:RegisterEventCallback("DISPLAY_SIZE_CHANGED", RefreshScale)
	BFL:RegisterEventCallback("UI_SCALE_CHANGED", RefreshScale)
	BFL:RegisterEventCallback("CVAR_UPDATE", function(name)
		if type(name) ~= "string" or BFL:IsSecret(name) then return end
		name = name:lower()
		if name == "uiscale" or name == "useuiscale" then
			self:QueueScaleRefresh(true, true)
		elseif name == "gxmaximize" then
			self:QueueScaleRefresh(false, true)
		end
	end)
	BFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", function()
		if self.resizeStopAfterCombat then self:StopMainWindowResize(BFL.MainFrame) end
		if self.sizeAfterCombat then
			self:ApplySize()
			self:ApplyScale()
			self:RefreshMainWindowSettings()
		end
		if self.scaleRefreshAfterCombat or self.displayTextRefreshAfterCombat then self:QueueScaleRefresh(false, true) end
		if self.positionAfterCombat then self:ApplyPosition() end
		if self.lockAfterCombat then self:ApplyLock() end
		self:ApplyClamping()
	end)
	self:QueueScaleRefresh(true)
end

function FrameSettings:QueueScaleRefresh(resetReference, refreshText)
	self.resetScaleReference = self.resetScaleReference or resetReference
	self.refreshDisplayText = self.refreshDisplayText or refreshText
	if self.scaleRefreshPending then return end

	self.scaleRefreshPending = true
	C_Timer.After(0, function()
		self.scaleRefreshPending = nil
		if self.resetScaleReference then
			self.referenceUIScale = UIParent:GetEffectiveScale()
			self.resetScaleReference = nil
		end
		self:ApplyScale()
		if not self.scaleRefreshAfterCombat and not self.db.useUIPanelSystem then
			self:ApplyPosition()
		end
		self:ApplyClamping()
		if self.refreshDisplayText then
			self.refreshDisplayText = nil
			self:QueueDisplayTextRefresh()
		end
	end)
end

function FrameSettings:QueueDisplayTextRefresh()
	self.displayTextRefreshGeneration = (self.displayTextRefreshGeneration or 0) + 1
	local generation = self.displayTextRefreshGeneration
	-- A mode switch can emit several scale/CVar events while native font metrics
	-- are settling. Only the last request refreshes BFL's own text regions.
	C_Timer.After(0.15, function()
		if generation ~= self.displayTextRefreshGeneration then return end
		if InCombatLockdown() then
			self.displayTextRefreshAfterCombat = true
			return
		end
		self.displayTextRefreshAfterCombat = nil
		if BFL.FontManager and BFL.FontManager.RefreshDisplayFonts then
			BFL.FontManager:RefreshDisplayFonts()
		end
		-- Measure group counters on the next frame, after button/font rebinding.
		C_Timer.After(0, function()
			if generation ~= self.displayTextRefreshGeneration then return end
			if InCombatLockdown() then self.displayTextRefreshAfterCombat = true; return end
			local list = BFL:GetModule("FriendsList")
			if list and list.RefreshGroupHeadersAfterDisplayChange then list:RefreshGroupHeadersAfterDisplayChange() end
		end)
	end)
end

function FrameSettings:ApplySettings()
	if not BFL.MainFrame then
		return
	end

	self:ApplySize()
	self:ApplyScale()
	self:ApplyPosition()
	self:ApplyLock()
	self:ApplyClamping()
	self:RefreshMainWindowSettings()
end

function FrameSettings:ApplyClamping()
	local frame = BFL.MainFrame
	if not frame or IsMainWindowFitted(frame) then
		return
	end

	if InCombatLockdown() and frame:IsProtected() then return end
	frame:SetClampedToScreen(true)
	if not (frame.SetClampRectInsets and frame.GetRect and BFL.WindowGeometry) then return end
	local geometry = BFL.WindowGeometry
	local left, bottom, width, height = geometry:GetRect(frame)
	if not left then return end
	local minLeft, minBottom, maxRight, maxTop = left, bottom, left + width, bottom + height
	local function Include(tab)
		if not (tab and tab:IsShown()) then return end
		if tab.GetAlpha and tab:GetAlpha() <= 0 then return end
		local x, y, w, h = geometry:GetRect(tab)
		if not x then return end
		minLeft, minBottom = math.min(minLeft, x), math.min(minBottom, y)
		maxRight, maxTop = math.max(maxRight, x + w), math.max(maxTop, y + h)
	end
	local friendsUI = BFL:GetModule("FriendsUI")
	if friendsUI and friendsUI.IsModernActive and friendsUI:IsModernActive() then
		for _, tab in ipairs(friendsUI.sideTabs or {}) do
			if tab:IsShown() and tab:GetAlpha() > 0 then
				Include(tab)
				for _, key in ipairs({ "Background", "SelectedTexture", "HighlightTexture", "TabGlow", "ThemeGlow" }) do
					Include(tab[key])
				end
			end
		end
	end
	for index = 1, 5 do Include(frame["BottomTab" .. index]) end
	local ratio = geometry:GetRatio(frame)
	frame:SetClampRectInsets((minLeft - left) / ratio, (maxRight - left - width) / ratio,
		(maxTop - bottom - height) / ratio, (minBottom - bottom) / ratio)
	-- Updating the insets alone need not move an already positioned frame.
	-- Re-read after native clamping so clients which apply it immediately do not move twice.
	local currentLeft, currentBottom = geometry:GetRect(frame)
	if not currentLeft then return end
	local unionLeft = currentLeft + minLeft - left
	local unionTop = currentBottom + maxTop - bottom
	local fitLeft, fitTop = geometry:Fit(unionLeft, unionTop, maxRight - minLeft, maxTop - minBottom)
	local dx, dy = fitLeft - unionLeft, fitTop - unionTop
	if math.abs(dx) > .001 or math.abs(dy) > .001 then
		if frame.AdjustPointsOffset then
			-- Retain existing anchors, including Blizzard's UIPanel positioning.
			frame:AdjustPointsOffset(dx / ratio, dy / ratio)
		else
			geometry:SetTopLeft(frame, currentLeft + dx, currentBottom + height + dy)
		end
	end
end

function FrameSettings:RefreshMainWindowSettings()
	local settings = BFL:GetModule("Settings")
	if settings and settings.RefreshMainFrameControls then settings:RefreshMainFrameControls() end
end

function FrameSettings:RefreshMainWindowControls(frame)
	local button = frame.WindowLockButton
	if button then
		if not (InCombatLockdown() and frame:IsProtected()) then
			button:SetShown(self.db.showWindowLockButton ~= false)
		end
		button.Icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Textures\\"
			.. (self.db.lockWindow and "window-locked.tga" or "window-unlocked.tga"))
		button.Icon:SetVertexColor(BFL:GetThemeAccentColor())
	end
	local grip = frame.BFL_MainResizeGrip
	if grip then grip:SetShown(not self.db.lockWindow) end
end

function FrameSettings:InitializeMainWindowControls(frame)
	local button = frame.WindowLockButton
	if button then
		button.BFL_DarkNoButtonChrome = true
		local function ShowLockTooltip(control)
			BFL_Tooltip:SetOwner(control, "ANCHOR_TOP")
			BFL_Tooltip:SetText(self.db.lockWindow and BFL.L.configCenterUnlockWindow or BFL.L.SETTINGS_LOCK_WINDOW)
			BFL_Tooltip:Show()
		end
		button:SetScript("OnClick", function(control)
			self:ApplyLock(not self.db.lockWindow)
			if BFL_Tooltip and BFL_Tooltip:GetOwner() == control and BFL_Tooltip:IsShown() then
				ShowLockTooltip(control)
			end
		end)
		button:SetScript("OnEnter", ShowLockTooltip)
		local function HideLockTooltip(control)
			if BFL_Tooltip and BFL_Tooltip:GetOwner() == control then BFL_Tooltip:Hide() end
		end
		button:SetScript("OnLeave", HideLockTooltip)
		button:SetScript("OnHide", HideLockTooltip)
	end
	if frame.BFL_MainResizeGrip or not (frame.SetResizeBounds and frame.StartSizing) then return end

	local grip = CreateFrame("Button", nil, frame)
	grip:SetSize(20, 20)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetFrameLevel(frame:GetFrameLevel() + 5)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip.BFL_DarkManagedSubtree = true
	grip.BFL_SkipSkin = true
	grip:SetScript("OnMouseDown", function(_, mouseButton)
		if mouseButton ~= "LeftButton" or self.db.lockWindow or (InCombatLockdown() and frame:IsProtected()) then return end
		if not self:PrepareMainWindowGeometry(frame) then return end
		frame.BFL_MainWindowResizing = true
		frame:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function(_, mouseButton)
		if mouseButton == "LeftButton" then self:StopMainWindowResize(frame) end
	end)
	frame.BFL_MainResizeGrip = grip
end

function FrameSettings:StopMainWindowResize(frame)
	if not frame or not frame.BFL_MainWindowResizing then return end
	if InCombatLockdown() and frame:IsProtected() then
		self.resizeStopAfterCombat = true
		return
	end
	self.resizeStopAfterCombat = nil
	frame.BFL_MainWindowResizing = nil
	frame:StopMovingOrSizing()
	self:ApplySize(math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5))
	self:SavePosition()
end

function FrameSettings:ApplyLock(locked)
	local frame = BFL.MainFrame
	if not frame then
		return
	end

	local isLocked = locked
	if isLocked == nil then
		isLocked = self.db.lockWindow
	end

	-- Save if explicitly changed
	if locked ~= nil then
		self.db.lockWindow = locked
	end

	if InCombatLockdown() and frame:IsProtected() then
		self.lockAfterCombat = true
		self:RefreshMainWindowControls(frame)
		if locked ~= nil then self:RefreshMainWindowSettings() end
		return
	end
	self.lockAfterCombat = nil
	if isLocked then self:StopMainWindowResize(frame) end
	frame:SetMovable(not isLocked)
	if frame.BFL_MainResizeGrip then frame:SetResizable(not isLocked) end
	if isLocked then
		frame:RegisterForDrag() -- Unregister drag events
	else
		frame:RegisterForDrag("LeftButton")
	end
	self:RefreshMainWindowControls(frame)
	if locked ~= nil then self:RefreshMainWindowSettings() end
end

function FrameSettings:ApplySize(bgWidth, bgHeight)
	local frame = BFL.MainFrame
	if not frame then
		return
	end

	local layoutKey = self:GetLayoutKey()
	self:EnsureLayout(layoutKey)
	local currentSize = self.db.mainFrameSize[layoutKey]
	local width = bgWidth or currentSize.width
	local height = bgHeight or currentSize.height
	if layoutKey == LEGACY_LAYOUT_KEY then
		width = math.floor(width + 0.5)
		height = math.floor(height + 0.5)
	end

	-- Clamp values
	local minWidth, maxWidth, minHeight, maxHeight = self:GetSizeLimits(layoutKey)
	width = math.max(minWidth, math.min(maxWidth, width))
	height = math.max(minHeight, math.min(maxHeight, height))

	-- Persist normalized Legacy dimensions as well as explicit setting changes.
	-- This removes stale fractional values from SavedVariables permanently.
	local sizeChanged = math.abs(currentSize.width - width) > 0.001 or math.abs(currentSize.height - height) > 0.001
	if bgWidth or bgHeight or layoutKey == LEGACY_LAYOUT_KEY then
		currentSize.width = width
		currentSize.height = height
	end

	if (InCombatLockdown() and frame:IsProtected()) or not self:PrepareMainWindowGeometry(frame) then
		self.sizeAfterCombat = InCombatLockdown() or nil
		return
	end
	self.sizeAfterCombat = nil
	if frame.BFL_MainResizeGrip then frame:SetResizeBounds(minWidth, minHeight, maxWidth, maxHeight) end
	if math.abs(frame:GetWidth() - width) > 0.001 or math.abs(frame:GetHeight() - height) > 0.001 then
		frame:SetSize(width, height)
	end
	if sizeChanged and (bgWidth or bgHeight) then
		self:ApplyScale()
		self:ApplyClamping()
		self:RefreshMainWindowSettings()
		local list = BFL:GetModule("FriendsList")
		if list and list.RenderDisplay and frame:IsShown() then list:RenderDisplay() end
	end
	if sizeChanged and bgWidth and BFL.ApplyTabFonts then
		C_Timer.After(0, function()
			BFL:ApplyTabFonts()
		end)
	end
	-- BFL:DebugPrint("FrameSettings: Applied size " .. width .. "x" .. height)
end

function FrameSettings:ApplyScale(scale)
	local frame = BFL.MainFrame
	if not frame then
		return
	end

	local newScale = scale or self.db.windowScale
	-- Clamp values
	newScale = math.max(MIN_SCALE, math.min(MAX_SCALE, newScale))

	-- Save if explicitly changed
	if scale then
		self.db.windowScale = newScale
	end

	if not self:PrepareMainWindowGeometry(frame) then
		self.scaleRefreshAfterCombat = InCombatLockdown() or nil
		return
	end
	local uiScale = UIParent:GetEffectiveScale()
	local relativeScale = newScale * (self.referenceUIScale or uiScale) / uiScale
	-- Preserve the selected scale while keeping the close button and resize grip accessible.
	local width, height = frame:GetWidth(), frame:GetHeight()
	local ui = BFL:GetModule("FriendsUI")
	local railWidth = 0
	for _, tab in ipairs(ui and ui.IsModernActive and ui:IsModernActive() and ui.sideTabs or {}) do
		if tab:IsShown() then railWidth = math.max(railWidth, tab:GetWidth() + 8) end
	end
	relativeScale = math.min(relativeScale, UIParent:GetWidth() / math.max(1, width + railWidth),
		UIParent:GetHeight() / math.max(1, height))
	if frame:GetScale() ~= relativeScale then
		if InCombatLockdown() and frame:IsProtected() then
			self.scaleRefreshAfterCombat = true
			return
		end
		frame:SetScale(relativeScale)
	end
	self.scaleRefreshAfterCombat = nil

	local settings = BFL:GetModule("SettingsDesigner")
	self:ApplyAuxiliaryScale(settings and settings.GetFrame and settings:GetFrame())
	local tagEditor = BFL:GetModule("FriendTagEditor")
	if tagEditor and tagEditor.frame then
		tagEditor:FitWindow()
		self:ApplyAuxiliaryScale(tagEditor.frame)
	end
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.active then
		self:FitSettingsWindow(review.frame)
		BFL:GetModule("Settings"):RefreshVisibleWindowAnchor()
	end
	if scale then
		self:ApplyClamping()
		self:RefreshMainWindowSettings()
	end
end

function FrameSettings:ApplyAuxiliaryScale(window)
	if not (window and BFL.MainFrame) then return end

	-- Legacy Settings already inherits the main frame's scale. Keep the
	-- independent windows in step while allowing them to fit smaller screens.
	local fit = math.min(
		UIParent:GetWidth() / math.max(1, window:GetWidth()),
		UIParent:GetHeight() / math.max(1, window:GetHeight())
	)
	window:SetScale(math.min(BFL.MainFrame:GetScale(), fit))
end

local SETTINGS_MIN_WIDTH, SETTINGS_MIN_HEIGHT = 640, 520

local function GetSettingsWindowSize(saved, maxWidth, maxHeight)
	local width, height = 1170, 800
	if BFL.IsClassic then
		-- Leave room for the friends list and action bars at Classic's larger UI scales.
		width = math.min(width, math.floor(maxWidth * 0.70))
		height = math.min(height, math.floor(maxHeight * 0.80))
	end
	return math.min(maxWidth, math.max(SETTINGS_MIN_WIDTH, tonumber(saved.width) or width)),
		math.min(maxHeight, math.max(SETTINGS_MIN_HEIGHT, tonumber(saved.height) or height))
end

function FrameSettings:FitSettingsWindow(frame)
	local parentRatio = frame:GetParent():GetEffectiveScale() / UIParent:GetEffectiveScale()
	local preferredScale = frame.BFL_DockDisabled and BFL.MainFrame and BFL.WindowGeometry:GetRatio(BFL.MainFrame) or 1
	frame:SetScale(math.min(preferredScale, (UIParent:GetWidth() - 24) / (SETTINGS_MIN_WIDTH * parentRatio),
		(UIParent:GetHeight() - 42) / (SETTINGS_MIN_HEIGHT * parentRatio)))
	local ratio = BFL.WindowGeometry:GetRatio(frame)
	local maxWidth = (UIParent:GetWidth() - 24) / ratio
	local maxHeight = (UIParent:GetHeight() - 42) / ratio
	local width, height = GetSettingsWindowSize(self.db.settingsWindowSize or {}, maxWidth, maxHeight)
	frame:SetResizeBounds(math.min(SETTINGS_MIN_WIDTH, maxWidth), math.min(SETTINGS_MIN_HEIGHT, maxHeight), maxWidth, maxHeight)
	frame:SetSize(width, height)
	frame.CategoryList:SetWidth(width < 800 and 156 or 174)
	local msuf = BFL:GetModule("MSUFSkin")
	if msuf and msuf.LayoutSettingsCaption then msuf:LayoutSettingsCaption(frame) end
end

function FrameSettings:DockSettingsWindow(frame, owner, rightGap, topOffset, leftGap, preferredSide)
	if frame.BFL_Resizing then return false end

	local geometry = BFL.WindowGeometry
	local left, bottom, ownerWidth, ownerHeight = geometry:GetRect(owner)
	if not left then return false end

	local ratio = geometry:GetRatio(frame)
	local screenWidth, screenHeight = UIParent:GetSize()
	local width, height = GetSettingsWindowSize(self.db.settingsWindowSize or {},
		(screenWidth - 24) / ratio, (screenHeight - 42) / ratio)
	local margin, verticalGap = 4, 5
	local rightRoom = screenWidth - margin - left - ownerWidth - rightGap
	local leftRoom = left - leftGap - margin
	local side, room = "right", rightRoom
	if (preferredSide == "left" and leftRoom >= width * ratio)
		or (rightRoom < width * ratio and leftRoom > rightRoom) then
		side, room = "left", leftRoom
	end

	local ownerTop = bottom + ownerHeight
	local x, top = left
	if room >= math.min(width, SETTINGS_MIN_WIDTH) * ratio then
		width = math.min(width, room / ratio)
	else
		local below = bottom - verticalGap - margin
		local above = screenHeight - margin - ownerTop - verticalGap
		if math.max(below, above) >= math.min(height, SETTINGS_MIN_HEIGHT) * ratio then
			if below >= above then
				top = bottom - verticalGap
				height = math.min(height, below / ratio)
				side = "below"
			else
				height = math.min(height, above / ratio)
				top = ownerTop + verticalGap + height * ratio
				side = "above"
			end
		else
			-- If neither direction fits, keep the Friends controls above the Settings overlay.
			local friendsUI = BFL:GetModule("FriendsUI")
			local header = friendsUI and friendsUI.root and friendsUI.root.BattleNetBar
			local _, headerBottom
			if header and header:IsShown() then _, headerBottom = geometry:GetRect(header) end
			top = math.min(screenHeight - margin, (headerBottom or ownerTop - 48 * geometry:GetRatio(owner)) - verticalGap)
			height = math.min(height, math.max(math.min(height, 320), (top - margin) / ratio))
			x = left > screenWidth - left - ownerWidth and margin or screenWidth - margin - width * ratio
			side = "overlay"
		end
	end

	if frame:GetWidth() ~= width or frame:GetHeight() ~= height then frame:SetSize(width, height) end
	if not top then
		return geometry:Dock(frame, owner, rightGap, topOffset, leftGap, side)
	end

	x, top = geometry:Fit(x, top, width * ratio, height * ratio, margin)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", owner, "TOPLEFT", (x - left) / ratio, (top - ownerTop) / ratio)
	return true, side
end

-- Classic does not load FriendsUI, which normally tracks the owner's position.
function FrameSettings:AnchorClassicSettings(frame, owner)
	if not frame.BFL_ClassicDockHooked then
		frame.BFL_ClassicDockHooked = true
		frame:HookScript("OnUpdate", function()
			if frame.BFL_DockDisabled or frame.BFL_Resizing then return end
			local left, bottom, width, height = owner:GetRect()
			local last = frame.BFL_DockGeometry
			if not last or last[1] ~= left or last[2] ~= bottom or last[3] ~= width or last[4] ~= height then
				self:AnchorClassicSettings(frame, owner)
			end
		end)
	end
	if frame.BFL_DockDisabled or frame.BFL_Resizing then return end
	if InCombatLockdown() and frame:IsProtected() then
		frame.BFL_DockGeometry = nil
		return
	end
	local gap = 5 * BFL.WindowGeometry:GetRatio(owner)
	local anchored, side = self:DockSettingsWindow(frame, owner, gap, 0, gap)
	frame.BFL_DockSide = side
	frame.BFL_DockGeometry = anchored and { owner:GetRect() } or nil
end

function FrameSettings:IsSettingsWindowDetached()
	return self.db ~= nil and self.db.settingsWindowDetached == true
end

function FrameSettings:SaveSettingsWindowPosition(frame)
	local x, y, _, height = BFL.WindowGeometry:GetRect(frame)
	if x then
		BFL:GetModule("DB"):Set("settingsWindowPosition", { x = x, top = y + height })
	end
end

function FrameSettings:ApplySettingsWindowAttachment(frame)
	local detached = self:IsSettingsWindowDetached()
	frame.BFL_DockDisabled = detached
	local parent = detached and UIParent or BetterFriendsFrame
	if parent and frame:GetParent() ~= parent then
		local strata, level = frame:GetFrameStrata(), frame:GetFrameLevel()
		frame:SetParent(parent)
		-- Parenting can inherit the new parent's strata and level.
		if frame:GetFrameStrata() ~= strata then frame:SetFrameStrata(strata) end
		if frame:GetFrameLevel() ~= level then frame:SetFrameLevel(level) end
		frame.BFL_DockGeometry = nil
		self:FitSettingsWindow(frame)
	end
	if frame.BFL_SettingsDragHandle then frame.BFL_SettingsDragHandle:SetShown(detached) end
	frame:SetMovable(detached)
	frame:SetClampedToScreen(detached)
	if detached and not frame.BFL_SettingsDragging and not frame.BFL_Resizing then
		local pos = self.db.settingsWindowPosition
		local geometry = BFL.WindowGeometry
		local ratio = geometry:GetRatio(frame)
		local width, height = frame:GetWidth() * ratio, frame:GetHeight() * ratio
		local x = type(pos) == "table" and tonumber(pos.x)
		local top = type(pos) == "table" and tonumber(pos.top)
		if not x or x ~= x or not top or top ~= top then
			x, top = (UIParent:GetWidth() - width) / 2, (UIParent:GetHeight() + height) / 2
		end
		x, top = geometry:Fit(x, top, width, height, 4)
		geometry:SetTopLeft(frame, x, top)
	end
	return detached
end

function FrameSettings:GetSettingsTitleActionLayout(frame, left, top, width)
	-- EllesmereUI's shell draws a 25px title strip at the top edge.
	local eui = BFL:GetEffectiveTheme() == "ellesmereui"
	local buttonWidth, buttonHeight, iconSize = 22, 20, 13
	local y, leftInset, rightInset, gap = -4, 10, -34, 3
	if eui then
		buttonWidth, buttonHeight, iconSize = 26, 25, 14
		y, leftInset = 0, 7
	end
	local geometry = BFL.WindowGeometry
	local close = frame.CloseButton
	if left and close then
		local closeX, closeY, _, closeHeight = geometry:GetRect(close)
		if closeX then
			local ratio = geometry:GetRatio(frame)
			if not eui then y = (closeY + closeHeight / 2 - top) / ratio + buttonHeight / 2 end
			rightInset = (closeX - left - width) / ratio - gap
		end
	end
	return buttonWidth, buttonHeight, iconSize, y, leftInset, rightInset, gap
end

function FrameSettings:RefreshSettingsWindowControls(frame)
	local button = frame.BFL_SettingsAnchorButton
	if not button then return end
	local theme = BFL:GetEffectiveTheme()
	if theme == "blizzard" or theme == "ellesmereui" then
		local left, bottom, width, height = BFL.WindowGeometry:GetRect(frame)
		local buttonWidth, buttonHeight, iconSize, y, inset =
			self:GetSettingsTitleActionLayout(frame, left, left and bottom + height, width)
		button:SetSize(buttonWidth, buttonHeight)
		button.Icon:SetSize(iconSize, iconSize)
		button:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, y)
	else
		button:SetSize(26, 22)
		button.Icon:SetSize(12, 12)
		button:SetPoint("TOPLEFT", frame, "TOPLEFT", 7, -3)
	end
	local level = frame:GetFrameLevel() + 1
	for _, chrome in pairs({ frame.NineSlice, frame.TitleContainer }) do
		level = math.max(level, chrome:GetFrameLevel() + 1)
	end
	button:SetFrameLevel(level)
	frame.BFL_SettingsDragHandle:SetFrameLevel(level)
	button.Icon:SetTexture(self:IsSettingsWindowDetached() and "Interface\\AddOns\\BetterFriendlist\\Icons\\move.blp"
		or "Interface\\AddOns\\BetterFriendlist\\Icons\\anchor.blp")
	if theme == "blizzard" then
		button.Icon:SetVertexColor(1, 1, 0)
	else
		button.Icon:SetVertexColor(BFL:GetThemeAccentColor())
	end
end

function FrameSettings:InitializeSettingsWindow(frame)
	if frame.BFL_ResizeGrip then return end
	frame:SetResizable(true)
	local grip = CreateFrame("Button", nil, frame)
	grip:SetSize(20, 20)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip.BFL_DarkManagedSubtree = true
	grip:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then return end
		frame.BFL_Resizing = true
		frame.BFL_SettingsResizeStartWidth, frame.BFL_SettingsResizeStartHeight = frame:GetSize()
		frame:StartSizing("BOTTOMRIGHT")
	end)
	local function StopSizing()
		if not frame.BFL_Resizing then return end
		frame.BFL_Resizing = nil
		frame:StopMovingOrSizing()
		local width, height = math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5)
		local widthChanged = width ~= math.floor(frame.BFL_SettingsResizeStartWidth + 0.5)
		local heightChanged = height ~= math.floor(frame.BFL_SettingsResizeStartHeight + 0.5)
		if widthChanged or heightChanged then
			local db = BFL:GetModule("DB")
			local saved = db:Get("settingsWindowSize") or {}
			db:Set("settingsWindowSize", {
				width = widthChanged and width or saved.width,
				height = heightChanged and height or saved.height,
			})
		end
		local settings = BFL:GetModule("Settings")
		if settings then settings:RefreshVisibleWindowAnchor() end
	end
	grip:SetScript("OnMouseUp", StopSizing)
	frame.BFL_StopResize = StopSizing
	frame:HookScript("OnHide", StopSizing)
	frame:HookScript("OnSizeChanged", function()
		frame.CategoryList:SetWidth(frame:GetWidth() < 800 and 156 or 174)
	end)
	frame.BFL_ResizeGrip = grip

	local handle = CreateFrame("Frame", nil, frame)
	frame.BFL_SettingsDragHandle = handle
	handle:SetPoint("TOPLEFT", frame, "TOPLEFT", 65, 0)
	handle:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -65, -23)
	handle:EnableMouse(true)
	handle:RegisterForDrag("LeftButton")
	handle:Hide()
	handle:SetScript("OnDragStart", function()
		if not self:IsSettingsWindowDetached() or frame.BFL_Resizing then return end
		frame.BFL_SettingsDragging = true
		frame:StartMoving()
	end)
	local function StopDragging()
		if not frame.BFL_SettingsDragging then return end
		frame.BFL_SettingsDragging = nil
		frame:StopMovingOrSizing()
		frame:SetUserPlaced(false)
		self:SaveSettingsWindowPosition(frame)
	end
	handle:SetScript("OnDragStop", StopDragging)
	frame:HookScript("OnHide", StopDragging)

	local button = BFL.SettingsComponents:CreateButton(frame, "", function()
		local db = BFL:GetModule("DB")
		local detached = not self:IsSettingsWindowDetached()
		if detached then
			local saved = db:Get("settingsWindowPosition")
			if type(saved) ~= "table" or not saved.x then self:SaveSettingsWindowPosition(frame) end
		elseif BetterFriendsFrame and not BetterFriendsFrame:IsShown() then
			if ShowBetterFriendsFrame then ShowBetterFriendsFrame() end
		end
		db:Set("settingsWindowDetached", detached)
		BFL:GetModule("Settings"):RefreshVisibleWindowAnchor()
		self:RefreshSettingsWindowControls(frame)
	end)
	frame.BFL_SettingsAnchorButton = button
	button.BFL_SettingsTitleAction = true
	button.Icon = button:CreateTexture(nil, "OVERLAY")
	button.Icon:SetSize(12, 12)
	button.Icon:SetPoint("CENTER")
	button:SetScript("OnEnter", function(owner)
		BFL_Tooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT")
		BFL_Tooltip:SetText(BFL.L[self:IsSettingsWindowDetached() and "SETTINGS_WINDOW_ATTACH" or "SETTINGS_WINDOW_DETACH"])
		BFL_Tooltip:Show()
	end)
	button:SetScript("OnLeave", function(owner)
		if BFL_Tooltip:GetOwner() == owner then BFL_Tooltip:Hide() end
	end)
	self:RefreshSettingsWindowControls(frame)
end

function FrameSettings:ResetSettingsWindowSize()
	BFL:GetModule("DB"):Set("settingsWindowSize", {})
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.active then
		self:FitSettingsWindow(review.frame)
		BFL:GetModule("Settings"):RefreshVisibleWindowAnchor()
	end
end

function FrameSettings:ApplyPosition()
	local frame = BFL.MainFrame
	if not frame then
		return
	end
	if self.db.useUIPanelSystem or IsMainWindowFitted(frame) then return end
	if InCombatLockdown() and frame:IsProtected() then
		self.positionAfterCombat = true
		return
	end
	self.positionAfterCombat = nil

	local pos = self.db.mainFramePosition[self:GetPositionKey()]
	if pos and pos.point then
		frame:ClearAllPoints()
		local x = tonumber(pos.x) or 0
		local y = tonumber(pos.y) or 0
		if x ~= x or math.abs(x) == math.huge then x = 0 end
		if y ~= y or math.abs(y) == math.huge then y = 0 end
		-- Valid offsets can exceed 5000 on wide screens or at a small UI scale.
		if BFL.WindowGeometry and frame.GetEffectiveScale and UIParent.GetWidth then
			local ratio = BFL.WindowGeometry:GetRatio(frame)
			local limitX = UIParent:GetWidth() / ratio + frame:GetWidth()
			local limitY = UIParent:GetHeight() / ratio + frame:GetHeight()
			x = math.max(-limitX, math.min(limitX, x))
			y = math.max(-limitY, math.min(limitY, y))
		end
		frame:SetPoint(pos.point, UIParent, pos.relativePoint or pos.point, x, y)
	else
		-- Default position if nothing saved
		frame:ClearAllPoints()
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end
end

function FrameSettings:SavePosition()
	local frame = BFL.MainFrame
	if not frame then
		return
	end

	-- Preserve the saved floating position while a window manager owns the geometry.
	if self.db.useUIPanelSystem or IsMainWindowFitted(frame) then return end
	local point, _, relativePoint, x, y = frame:GetPoint()
	if frame.GetRect and BFL.WindowGeometry then
		local geometry = BFL.WindowGeometry
		local left, bottom, _, height = geometry:GetRect(frame)
		if left then
			local ratio = geometry:GetRatio(frame)
			point, relativePoint = "TOPLEFT", "TOPLEFT"
			x, y = left / ratio, (bottom + height - UIParent:GetHeight()) / ratio
		end
	end

	if point then
		self.db.mainFramePosition[self:GetPositionKey()] = {
			point = point,
			relativePoint = relativePoint,
			x = x,
			y = y,
		}
		-- BFL:DebugPrint("FrameSettings: Position saved")
	end
end

function FrameSettings:ResetDefaults()
	-- Reset to defaults defined in Database.lua indirectly
	self.db.windowScale = 1.0
	local layoutKey = self:GetLayoutKey()
	local width, height = self:GetDefaultSize(layoutKey)
	self.db.mainFrameSize[layoutKey] = { width = width, height = height }

	-- Reset position to center
	self.db.mainFramePosition[self:GetPositionKey()] = {
		point = "CENTER",
		relativePoint = "CENTER",
		x = 0,
		y = 0,
	}

	self:ApplySettings()
	print("|cff00ff00BetterFriendlist:|r Frame settings reset to defaults.")
end
