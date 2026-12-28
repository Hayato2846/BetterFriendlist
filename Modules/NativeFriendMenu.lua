-- Route hardware clicks to Blizzard's hyperlink handler.
local _, BFL = ...
local FriendMenu = BFL:RegisterModule("NativeFriendMenu", {})
local layers = {}
local whoRows = {}
local brokerLayers = {}
local messageLayers = {}
local menuLinks = {}
local menuGamepadClicks = {}
local heldLinks, linkLayers = {}, {}
local watchesRelease = false
local dragTracker, linkDrag

local function BlockHeldLink(state)
	for _, held in pairs(heldLinks) do
		if held == state then state.blocked = true; break end
	end
end

local function SetLinkIdentity(state, identity)
	if not BFL.FriendActions.Same(state.identity, identity) then BlockHeldLink(state) end
	state.identity = identity
end

local function CanUseLink(state, fresh)
	if state.blocked then return false end
	if state.identity == nil or BFL.FriendActions.Resolve(state.identity, fresh == true, true) then return true end
	BlockHeldLink(state)
	return false
end

local function PressLink(state, button, skipDrag)
	if state.identity == nil or not button then return end
	if watchesRelease then heldLinks[button] = state end
	if not CanUseLink(state, true) then
		state.hit:Hide()
	elseif state.trackDrag and not skipDrag then
		state.trackDrag(button)
	end
end
local rowsByLayer = {}
local linkText = string.rep("M", 64)
local DOUBLE_CLICK_WINDOW = 0.3

function FriendMenu:GetGamepadRow(control)
	return rowsByLayer[control]
end

local function IsStreamerChatLinkClick()
	local streamer = BFL.StreamerMode
	return streamer and streamer:IsActive() and IsModifiedClick and IsModifiedClick("CHATLINK") == true
end

local function CanRouteLink()
	return not IsStreamerChatLinkClick()
end

local function SafeName(name)
	return not BFL:IsSecret(name) and type(name) == "string" and name ~= "" and name ~= "???"
		and not name:find("[:%c]") and (not name:find("|", 1, true) or name:match("^|K[%w]+|k$"))
end

local function BindCharacterLink(text, name)
	text:SetFormattedText("|Hplayer:%s|h%s|h", name, linkText)
end

local function IsBattleNetAccountID(id)
	return not BFL:IsSecret(id) and type(id) == "number" and id > 0 and id < math.huge and id % 1 == 0
end

local function BindLink(friends, friend, text, isBroker)
	if not friends:IsReadableInviteRecord(friend) or friend._isMock then return false end
	if friend.type == "bnet" then
		local id, name = friend.bnetAccountID, friend.accountName
		if not IsBattleNetAccountID(id) then return false end
		if isBroker then
			-- The broker display name can be a fallback label. Use the API name for the link.
			local account = friend.accountInfo
			name = nil
			if friends:IsReadableInviteRecord(account) then name = account.accountName end
		end
		if not SafeName(name) and not BFL:IsSecret(name) then
			local account = C_BattleNet.GetAccountInfoByID(id)
			if not friends:IsReadableInviteRecord(account) then return false end
			name = account.accountName
		end
		if not SafeName(name) and not BFL:IsSecret(name) then return false end
		-- The engine formats secret account names without Lua reading or concatenating them.
		text:SetFormattedText("|HBNplayer:%s:%d:0:BN_WHISPER:%s|h%s|h", name, id, name, linkText)
		return true
	end
	if friend.type == "wow" then
		local name = isBroker and friend.fullName or friend.name
		if SafeName(name) then
			BindCharacterLink(text, name)
			return true
		end
	end
	return false
end

local function RunRowScript(row, script, ...)
	local handler = row:GetScript(script)
	if handler then return handler(row, ...) end
end

local function StopTrackingLinkDrag()
	local drag = linkDrag
	linkDrag = nil
	if not drag then return end
	dragTracker:SetScript("OnUpdate", nil)
	if drag.started then RunRowScript(drag.row, "OnDragStop", "LeftButton") end
end

local function ShowCatch(state, catch)
	local previous = state.activeCatch
	if previous ~= catch then
		state.activeCatch = catch
		state.pressedFriend, state.pressedButton = nil, nil
		if previous then previous:Hide() end
	end
	catch:Show()
end

local function CancelDoubleClick(state)
	if not state.doubleClickTimer then return end
	state.doubleClickTimer:Cancel()
	state.doubleClickTimer = nil
	if state.hit:IsShown() then ShowCatch(state, state.catch) end
end

local function TrackLinkDrag(state, row, button)
	if not watchesRelease or linkDrag or button ~= "LeftButton" or state.activeCatch ~= state.leftCatch then return end
	local x, y = GetCursorPosition()
	local drag = { row = row, friend = row.friendData, x = x, y = y }
	linkDrag = drag
	dragTracker:SetScript("OnUpdate", function(self)
		if not state.hit:IsVisible() or not row:IsVisible() or row.friendData ~= drag.friend then
			StopTrackingLinkDrag()
			return
		end
		if not IsMouseButtonDown("LeftButton") then return end
		local currentX, currentY = GetCursorPosition()
		local dx, dy = currentX - drag.x, currentY - drag.y
		local threshold = 6 * UIParent:GetEffectiveScale()
		if dx * dx + dy * dy < threshold * threshold then return end
		self:SetScript("OnUpdate", nil)
		if not CanUseLink(state, true) then
			state.hit:Hide()
			return
		end
		drag.started = RunRowScript(row, "OnDragStart", "LeftButton")
		if drag.started then
			-- Cancel the native hyperlink release only after a row drag actually started.
			state.blocked = true
			state.hit:Hide()
			CancelDoubleClick(state)
		end
	end)
end

local function IsWhisperRecipient(friend, isWho)
	if not friend then return false end
	if isWho then return true end
	if BFL:IsSecret(friend.connected) then return false end
	if friend.type == "bnet" then
		if BFL.IsForever then return true end
		return not (BFL.IsOfflineTitleFriend and BFL.IsOfflineTitleFriend(friend, friend.connected == false))
	end
	return friend.connected == true
end

local function CanWhisper(friend, isWho)
	return IsWhisperRecipient(friend, isWho) and (not BFL.CanSendWhisper or BFL.CanSendWhisper())
end

local function UpdateWhisperRouting(friends, state)
	local mode
	if state.hasClickObserver then
		if state.who then
			local who = BFL:GetModule("WhoFrame")
			if who and who:GetSetting("whoDoubleClickAction", "whisper") ~= "invite"
				and not (IsAltKeyDown() or IsControlKeyDown() or IsShiftKeyDown())
			then mode = "double" end
		else
			if not ((IsControlKeyDown and IsControlKeyDown()) or (IsShiftKeyDown and IsShiftKeyDown())) then
				mode = friends:GetClickWhisperMode()
			end
		end
	end
	if mode and (not CanWhisper(state.friend, state.who) or not CanRouteLink()
		or (IsModifiedClick and IsModifiedClick("CHATLINK")))
	then mode = nil end
	if state.whisperMode ~= mode then
		CancelDoubleClick(state)
		state.whisperMode = mode
	end
	if not state.who and friends.GetSelectionCount and friends:GetSelectionCount() > 1 then
		-- A left click on any friend changes the selection without whispering.
		-- Only selected friends also need to intercept Blizzard's right click.
		local selectionCatch = state.owner.bflSelected and state:GetSelectionCatch() or state.catch
		CancelDoubleClick(state)
		state.whisperMode = nil
		ShowCatch(state, selectionCatch)
		return
	end
	local passLeft = mode == "single" or state.doubleClickTimer ~= nil
	ShowCatch(state, passLeft and state.leftCatch or state.catch)
end

local function LayoutLink(state, height)
	if height == state.height or height <= 0 then return end
	local text = state.text
	-- The clickable line box follows the font's metrics, which can differ from its size.
	local size = math.max(1, math.ceil(height))
	text:SetFont(STANDARD_TEXT_FONT, size, "")
	local lineHeight = text:GetLineHeight()
	while lineHeight > height and size > 1 do
		size = math.max(1, math.min(size - 1, math.floor(size * height / lineHeight)))
		text:SetFont(STANDARD_TEXT_FONT, size, "")
		lineHeight = text:GetLineHeight()
	end
	-- Give the last glyph room to finish past the clipped right edge.
	text:SetPoint("BOTTOMRIGHT", state.hit, "BOTTOMRIGHT", 2 * size + 12, 0)
	state.height = height
end

-- On Forever, opening the list before combat avoids blocked Smart Navigation
-- writes even when the first menu is opened in combat. Prepare just the empty
-- Blizzard frames, without loading the window or binding any player data.
local emptyRowFrames, prepareAfterCombat
function FriendMenu:OnPlayerLogin()
	if not BFL.IsForever or emptyRowFrames or not self:IsSupported() then return end
	if InCombatLockdown() then
		prepareAfterCombat = true
		return
	end
	prepareAfterCombat = nil
	local settings = BFL:GetModule("FrameSettings")
	local sizes = settings and settings.db and settings.db.mainFrameSize
	local size = type(sizes) == "table" and sizes[settings:GetLayoutKey()]
	-- One viewport at the minimum Table row height, plus partial rows.
	local savedHeight = type(size) == "table" and tonumber(size.height)
	local height = math.min(1600, savedHeight or 675)
	emptyRowFrames = {}
	for i = 1, math.ceil(height / 24) + 2 do
		local frame = CreateFrame("Frame", nil, nil, "InlineHyperlinkFrameTemplate")
		frame:Hide()
		emptyRowFrames[i] = frame
	end
end

local function TakeEmptyRowFrame(row)
	if not emptyRowFrames or #emptyRowFrames == 0 then return end
	local protected = row:IsProtected()
	if BFL:IsSecret(protected) or protected then return end
	local frame = emptyRowFrames[#emptyRowFrames]
	if pcall(frame.SetParent, frame, row) then return table.remove(emptyRowFrames) end
end

local function CreateLinkLayer(row, template, prepared)
	-- Use Blizzard's own template directly for row and Send Message hardware clicks.
	local hit = prepared or CreateFrame("Frame", nil, row, template or "InlineHyperlinkFrameTemplate")
	hit:Hide()
	if type(hit:GetScript("OnHyperlinkClick")) ~= "function" then return end
	hit:SetAllPoints(row)
	hit:SetClipsChildren(true)
	if not template then hit:EnableMouse(true) end
	hit:SetScript("OnHyperlinkEnter", nil)
	hit:SetScript("OnHyperlinkLeave", nil)

	local text = hit:CreateFontString(nil, "ARTWORK")
	text:SetFont(STANDARD_TEXT_FONT, 12, "")
	text:SetJustifyH("LEFT")
	text:SetJustifyV("MIDDLE")
	text:SetWordWrap(false)
	text:SetAlpha(0)
	text:SetPoint("TOPLEFT", hit, "TOPLEFT")
	text:SetPoint("BOTTOMRIGHT", hit, "BOTTOMRIGHT")
	local state = { hit = hit, text = text, owner = row }
	linkLayers[hit] = state
	linkLayers[text] = state
	if hit.HookScript then
		hit:HookScript("OnMouseDown", function(_, button) PressLink(state, button) end)
	end
	hit:SetScript("OnSizeChanged", function(_, _, height) LayoutLink(state, height) end)
	return state
end

local function CreateCatch(row, template)
	local catch = CreateFrame("Button", nil, row, template)
	catch:Hide()
	catch:SetAllPoints(row)
	return catch
end

local function CreateClickLayers(row, catchTemplate, linkTemplate, prepared)
	local state = CreateLinkLayer(row, linkTemplate, prepared)
	if not state then return end
	state.catch = CreateCatch(row, catchTemplate)
	return state
end

local function SetCatchLevel(state, level)
	state.catch:SetFrameLevel(level)
	state.leftCatch:SetFrameLevel(level)
	if state.bothCatch then state.bothCatch:SetFrameLevel(level) end
end

local function HideCatch(state)
	if state.activeCatch then
		state.activeCatch:Hide()
		state.activeCatch = nil
	end
end

local function CreateLayers(row, friends, isWho)
	local prepared = not isWho and BFL.IsForever and TakeEmptyRowFrame(row)
	local catchTemplate = isWho and "BFLNativeWhoCatchTemplate" or "BFLNativeFriendCatchTemplate"
	local state = CreateClickLayers(row, catchTemplate, nil, prepared)
	if not state then return end
	local hit, catch = state.hit, state.catch
	state.who = isWho
	if not isWho then catch:RegisterForDrag("LeftButton") end

	catch:SetScript("OnDoubleClick", function(_, ...)
		if state.whisperMode ~= "double" then RunRowScript(row, "OnDoubleClick", ...) end
	end)
	catch:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" or ((isWho or state.activeCatch == state.selectionCatch) and button == "RightButton") then
			state.pressedFriend, state.pressedButton = state.friend, button
		end
	end)
	catch:SetScript("OnMouseUp", function(self, button)
		if button ~= state.pressedButton then return end
		local pressed = state.pressedFriend
		state.pressedFriend, state.pressedButton = nil, nil
		local current = isWho and row.info or row.friendData
		if pressed and pressed == state.friend and pressed == current and self:IsMouseOver() then
			local target, groupKey = state.boundTarget, state.groupActionKey
			RunRowScript(row, "OnClick", button)
			-- The client chooses the click target on press. Arm the next press
			-- after selection and let the inherited hyperlink script do the whisper.
			if button == "LeftButton" and state.whisperMode == "double"
				and pressed == state.friend and target == state.boundTarget
				and groupKey == state.groupActionKey
				and self:IsVisible() and CanRouteLink()
			then
				CancelDoubleClick(state)
				local timer = C_Timer.NewTimer(DOUBLE_CLICK_WINDOW, function()
					state.doubleClickTimer = nil
					if state.hit:IsShown() then ShowCatch(state, state.catch) end
				end)
				state.doubleClickTimer = timer
				ShowCatch(state, state.leftCatch)
			end
		end
	end)
	local function DragStart(_, ...)
		state.pressedFriend = nil
		CancelDoubleClick(state)
		RunRowScript(row, "OnDragStart", ...)
	end
	local function DragStop(_, ...)
		RunRowScript(row, "OnDragStop", ...)
	end
	catch:SetScript("OnDragStart", DragStart)
	catch:SetScript("OnDragStop", DragStop)

	-- Observe the native action after Blizzard handles it. No addon click
	-- handler is installed on the link, and the inherited script stays intact.
	if type(hit.HookScript) == "function" then
		local ok, hooked = pcall(hit.HookScript, hit, "OnHyperlinkClick", function(_, _, _, button)
			CancelDoubleClick(state)
			if button == "LeftButton" and state.whisperMode == "single" and state.friend == row.friendData then
				BetterFriendsList_Button_OnClick(row, button, true)
			end
		end)
		state.hasClickObserver = ok and hooked ~= false
		if state.hasClickObserver and not isWho then
			state.trackDrag = function(button)
				TrackLinkDrag(state, row, button)
			end
			-- Keep the frame callbacks for clients that cannot report a global release.
			if not watchesRelease then
				hit:RegisterForDrag("LeftButton")
				hit:SetScript("OnDragStart", DragStart)
				hit:SetScript("OnDragStop", DragStop)
			end
		end
	end

	local function Enter()
		UpdateWhisperRouting(friends, state)
		if row.bflNativeHover then return end
		row.bflNativeHover = true
		if not isWho then friends:SetButtonSelectionVisual(row, row.bflSelected) end
		RunRowScript(row, "OnEnter")
	end
	local function Leave()
		CancelDoubleClick(state)
		if not row.bflNativeHover then return end
		row.bflNativeHover = nil
		if not isWho then friends:SetButtonSelectionVisual(row, row.bflSelected) end
		RunRowScript(row, "OnLeave")
	end
	state.leave = Leave
	-- The catch layer owns the row hover. Moving across the hidden link's
	-- glyphs must not clear the tooltip or the selected row's highlight.
	catch:SetScript("OnEnter", Enter)
	catch:SetScript("OnLeave", function(self)
		if self == state.activeCatch then Leave() end
	end)
	catch:SetScript("OnHide", function(self)
		if self ~= state.activeCatch then return end
		state.pressedFriend, state.pressedButton = nil, nil
		state.whisperMode = nil
		Leave()
	end)
	local leftCatch = CreateCatch(row, isWho and "BFLNativeWhoLeftCatchTemplate" or "BFLNativeBothCatchTemplate")
	state.leftCatch = leftCatch
	if not isWho then leftCatch:RegisterForDrag("LeftButton") end
	for _, script in ipairs({
		"OnDoubleClick", "OnMouseDown", "OnMouseUp", "OnDragStart", "OnDragStop", "OnEnter", "OnLeave", "OnHide",
	}) do
		leftCatch:SetScript(script, catch:GetScript(script))
	end
	if not isWho then
		function state:GetSelectionCatch()
			if not self.selectionCatch then
				local control = CreateCatch(row, "BFLNativeWhoCatchTemplate")
				control:RegisterForDrag("LeftButton")
				for _, script in ipairs({ "OnDoubleClick", "OnMouseDown", "OnMouseUp", "OnDragStart", "OnDragStop", "OnEnter", "OnLeave", "OnHide" }) do
					control:SetScript(script, catch:GetScript(script))
				end
				self.selectionCatch = control
				rowsByLayer[control] = row
			end
			self.selectionCatch:SetFrameLevel(catch:GetFrameLevel())
			return self.selectionCatch
		end
	end

	return state
end

local function HideBrokerLayers(state)
	state.pressedButton = nil
	state.hit:Hide()
	HideCatch(state)
end

local function RefreshBrokerLayer(state)
	if not state.friend then return end
	if not CanRouteLink() or not CanUseLink(state) then
		HideBrokerLayers(state)
		return
	end
	local unmodified = not (IsAltKeyDown() or IsShiftKeyDown() or (IsModifiedClick and IsModifiedClick("CHATLINK")))
	local passLeft = CanWhisper(state.friend)
	if not unmodified or (state.whisperOnly and not passLeft) then
		HideBrokerLayers(state)
		return
	end
	local catch = state.whisperOnly and state.leftCatch or (passLeft and state.bothCatch or state.catch)
	state.hit:Show()
	ShowCatch(state, catch)
end

local function CreateBrokerLayers(row)
	local state = CreateClickLayers(row, "BFLNativeFriendCatchTemplate")
	if not state then return end
	local catch = state.catch
	catch:SetScript("OnEnter", function() RunRowScript(row, "OnEnter") end)
	catch:SetScript("OnLeave", function(self)
		if self == state.activeCatch and row:IsVisible() then RunRowScript(row, "OnLeave") end
	end)
	catch:SetScript("OnMouseDown", function(_, button)
		state.pressedButton = button
		RunRowScript(row, "OnMouseDown", button)
	end)
	catch:SetScript("OnMouseUp", function(self, button)
		local pressedButton = state.pressedButton
		state.pressedButton = nil
		if pressedButton == button and state.friend and self:IsMouseOver() then
			RunRowScript(row, "OnMouseUp", button)
		end
	end)
	state.leftCatch = CreateCatch(row, "BFLNativeLeftCatchTemplate")
	state.bothCatch = CreateCatch(row, "BFLNativeBothCatchTemplate")
	for _, alternative in ipairs({ state.leftCatch, state.bothCatch }) do
		for _, script in ipairs({ "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp" }) do
			alternative:SetScript(script, catch:GetScript(script))
		end
	end
	-- LibQTip hides rows before releasing their scripts and reuses them for headers.
	row:HookScript("OnHide", function()
		state.friend = nil
		HideBrokerLayers(state)
	end)
	return state
end

local function HideLayers(row, state)
	if not state or not state.hit:IsShown() then return end
	state.hit:Hide()
	HideCatch(state)
	state.friend = nil
	state.boundTarget, state.groupActionKey = nil, nil
	state.whisperMode = nil
	state.leave()
	if state.inviteLevel then
		row.travelPassButton:SetFrameLevel(state.inviteLevel)
		state.inviteLevel = nil
	end
end

function FriendMenu:IsSupported()
	return BFL.Compat.SupportsNativeMenuExtensions()
		and type(SetItemRef) == "function" and type(GetMouseFoci) == "function"
end

local function HideClickLayers(state)
	if not state then return end
	state.hit:Hide()
	state.catch:Hide()
end

local function ReleaseMessagePress(button, state)
	if not state.pressed then return end
	state.pressed = nil
	button:SetButtonState("NORMAL")
end

local function UpdateMessagePress(event, mouseButton)
	if mouseButton ~= "LeftButton" then return end
	for button, state in pairs(messageLayers) do
		if state and event == "GLOBAL_MOUSE_UP" then
			ReleaseMessagePress(button, state)
		elseif state and state.hovered and button:IsEnabled() then
			local foci = GetMouseFoci and GetMouseFoci()
			local focus = foci and foci[1]
			if focus == state.catch or focus == state.hit then
				state.pressed = true
				button:SetButtonState("PUSHED", true)
			end
		end
	end
end

function FriendMenu:RefreshBrokerRouting()
	for _, state in pairs(brokerLayers) do
		if state and state.friend then RefreshBrokerLayer(state) end
	end
end

function FriendMenu:ShowWhisperUnavailable()
	if BFL.CanSendWhisper and not BFL.CanSendWhisper() and BFL:ShowWhisperRestrictionError() then return end
	if UIErrorsFrame and UIErrorsFrame.AddExternalErrorMessage then
		UIErrorsFrame:AddExternalErrorMessage(BFL.L.NATIVE_WHISPER_UNAVAILABLE)
	end
end

local function ClearGamepadLink(button)
	local click = menuGamepadClicks[button]
	if not click then return end
	if button.OnSmartNavClick == click.handler then button.OnSmartNavClick = click.previous end
	if click.catch and click.catch.OnSmartNavClick == click.handler then click.catch.OnSmartNavClick = nil end
	menuGamepadClicks[button] = nil
end

function FriendMenu:IsGamepadSendMessageControl(panel, button)
	local send = panel.SendMessageButton
	local state = send and messageLayers[send]
	return send == button or (state and (state.catch == button or state.hit == button))
end

local function RefreshMenuLink(state)
	if state.menu and CanRouteLink() and CanUseLink(state) and not (IsModifiedClick and IsModifiedClick("CHATLINK"))
		and (not BFL.CanSendWhisper or BFL.CanSendWhisper())
	then
		state.hit:Show()
		state.catch:Show()
	else
		HideClickLayers(state)
	end
end

local function CreateMenuLink(button)
	local state = CreateClickLayers(button, "BFLNativeWhisperCatchTemplate", "BFLNativeWhisperLinkTemplate")
	if not state then return end
	local hit, catch = state.hit, state.catch
	local function LayoutVisibleMenuLink()
		if not state.menu or not hit:IsVisible() then return end
		local height = button:GetHeight()
		-- Blizzard can give a pooled menu row a temporary 1x1 size during setup.
		if height > 1 then LayoutLink(state, height) end
	end
	hit:SetScript("OnSizeChanged", LayoutVisibleMenuLink)
	hit:SetScript("OnShow", function()
		-- A reused row can finish at the same size without a visible resize event.
		state.height = nil
		LayoutVisibleMenuLink()
	end)
	-- Keep Blizzard's menu hover while the separate link owns the left click.
	catch:SetScript("OnEnter", function()
		if state.menu then RunRowScript(button, "OnEnter") end
	end)
	catch:SetScript("OnLeave", function()
		if state.menu and button:IsVisible() then RunRowScript(button, "OnLeave") end
	end)
	-- The inherited script opens Blizzard chat before this visual cleanup runs.
	local hooked = hit:HookScript("OnHyperlinkClick", function(_, _, _, mouseButton)
		if mouseButton == "LeftButton" and state.menu then state.menu:Close() end
	end)
	if hooked == false then return end
	return state
end

local function AddWhisperMenuItem(self, root, label, bindLink, identity, friend, isCharacterContext)
	local canWhisper = not BFL.CanSendWhisper or BFL.CanSendWhisper()
	local restriction = not canWhisper and BFL.GetAgeVerificationRestrictionTooltip
		and BFL.GetAgeVerificationRestrictionTooltip()
	local element = BFL.CreateMenuButton(root, label, function(_, input, menu)
		if BFL.IsForever and GAMEPAD_FACE_BOTTOM and input and input.buttonName == GAMEPAD_FACE_BOTTOM then
			local gamepad = BFL:GetModule("ForeverGamepad")
			if gamepad and gamepad:WhisperFromMenu(menu, friend, isCharacterContext, identity) then return end
			return MenuResponse.Open
		end
		self:ShowWhisperUnavailable()
	end, {
		enabled = canWhisper,
		tooltip = restriction,
		tooltipTitle = label,
	})
	if not canWhisper or not element
		or not element.AddInitializer or not element.AddResetter
	then return end

	element:AddInitializer(function(button, _, menu)
		ClearGamepadLink(button)
		local state = menuLinks[button]
		if state then
			state.menu = nil
			HideClickLayers(state)
		end
		if type(SetItemRef) ~= "function" or not CanRouteLink() or not menu or not menu.Close then return end
		if state == nil then
			local ok, created = pcall(CreateMenuLink, button)
			state = ok and created or false
			menuLinks[button] = state
		end
		if not state then return end
		SetLinkIdentity(state, identity)
		if not CanUseLink(state) then return end
		local ok, bound = pcall(bindLink, state.text)
		if not ok or not bound then return end
		local level = button:GetFrameLevel()
		state.hit:SetFrameLevel(level + 1)
		state.catch:SetFrameLevel(level + 2)
		state.menu = menu
		RefreshMenuLink(state)
	end)
	if BFL.IsForever and GAMEPAD_FACE_BOTTOM and MenuInputContext and MenuResponse then
		element:AddInitializer(function(button, description, menu)
			local gamepad = BFL:GetModule("ForeverGamepad")
			if not gamepad or not gamepad:IsActive() or not gamepad:OwnsMenu(menu) or not description.Pick then return end
			local state = menuLinks[button]
			local catch = state and state.catch
			local function OnGamepadClick()
				if not gamepad:IsActive() then return end
				-- Pick uses the menu responder and its normal close path. The
				-- button name tags this input without clicking the mouse layer.
				description:Pick(MenuInputContext.MouseButton, GAMEPAD_FACE_BOTTOM)
			end
			menuGamepadClicks[button] = { handler = OnGamepadClick, previous = button.OnSmartNavClick, catch = catch }
			button.OnSmartNavClick = OnGamepadClick
			if catch then catch.OnSmartNavClick = OnGamepadClick end
		end)
	end
	element:AddResetter(function(button)
		ClearGamepadLink(button)
		local state = menuLinks[button]
		if state then
			SetLinkIdentity(state, nil)
			state.menu = nil
			HideClickLayers(state)
		end
	end)
end

function FriendMenu:AddCharacterWhisperMenuItem(root, name, label)
	AddWhisperMenuItem(self, root, label, function(text)
		if not SafeName(name) then return false end
		BindCharacterLink(text, name)
		return true
	end, nil, { type = "wow", name = name }, true)
end

function FriendMenu:AddFriendWhisperMenuItem(root, friend, isBroker, label, identity)
	local friends = BFL:GetModule("FriendsList")
	if not friends or not IsWhisperRecipient(friend) then return end
	if identity == nil then identity = BFL.FriendActions.Capture(friend) or false end
	AddWhisperMenuItem(self, root, label, function(text)
		local current = BFL.FriendActions.Resolve(identity, true, true)
		if not current then return false end
		if identity.kind == "bnet" then
			return BindLink(friends, { type = "bnet", bnetAccountID = identity.id, accountName = current.accountName }, text)
		end
		BindCharacterLink(text, identity.name)
		return true
	end, identity, friend)
end

local function CreateMessageLayers(button)
	local state = CreateClickLayers(button, "BFLNativeLeftCatchTemplate")
	if not state then return end
	local catch = state.catch
	-- Keep mouse motion reaching the link, as on broker rows, and reflect the
	-- upper layer's hover on the visible button.
	catch:SetScript("OnEnter", function(_, motion)
		if state.hovered then return end
		state.hovered = true
		button:LockHighlight()
		RunRowScript(button, "OnEnter", motion)
	end)
	local function Leave(_, motion)
		ReleaseMessagePress(button, state)
		if not state.hovered then return end
		state.hovered = nil
		button:UnlockHighlight()
		RunRowScript(button, "OnLeave", motion)
	end
	catch:SetScript("OnLeave", Leave)
	catch:SetScript("OnHide", Leave)
	return state
end

-- A failed recipient check disables Send Message. Keep the existing button
-- behavior for intentional link suppression (modifiers or chat restrictions).
function FriendMenu:UpdateSendMessage(friends, button, friend)
	local state = messageLayers[button]
	if not self:IsSupported() or not CanRouteLink() or not CanWhisper(friend)
		or (IsModifiedClick and IsModifiedClick("CHATLINK"))
	then
		HideClickLayers(state)
		return
	end
	if state == nil then
		local ok, created = pcall(CreateMessageLayers, button)
		state = ok and created or false
		messageLayers[button] = state
	end
	if not state then return end
	local identity = friends.selectedFriendAction
	if identity == nil then identity = BFL.FriendActions.Capture(friend) or false end
	SetLinkIdentity(state, identity)
	if not CanUseLink(state) then HideClickLayers(state); return false end
	local height = button:GetHeight()
	if height <= 0 then
		HideClickLayers(state)
		return
	end
	LayoutLink(state, height)
	local ok, bound = pcall(BindLink, friends, friend, state.text)
	if not ok or not bound then
		HideClickLayers(state)
		return false
	end
	local level = button:GetFrameLevel()
	state.hit:SetFrameLevel(level + 3)
	state.catch:SetFrameLevel(level + 4)
	state.hit:Show()
	state.catch:Show()
	return true
end

function FriendMenu:RefreshSelectionRouting(friends)
	for _, state in pairs(layers) do
		if state and not state.who and state.hit:IsVisible() then
			UpdateWhisperRouting(friends, state)
		end
	end
end

function FriendMenu:RefreshClickRouting()
	self:RefreshBrokerRouting()
	for _, state in pairs(menuLinks) do
		if state and state.menu then RefreshMenuLink(state) end
	end
	local friends = BFL:GetModule("FriendsList")
	if not friends then return end
	local canRoute = CanRouteLink()
	for row, state in pairs(layers) do
		if state and state.hit:IsVisible() then
			if canRoute and CanUseLink(state) then
				UpdateWhisperRouting(friends, state)
			else
				HideLayers(row, state)
			end
		elseif canRoute and state and state.identity and not state.blocked and row:IsVisible()
			and BFL.FriendActions.Same(state.identity, BFL.FriendActions.Capture(row.friendData)) then
			-- A temporary lookup failure may have hidden the link without
			-- changing the displayed roster. Rebind only the same recipient.
			self:UpdateRow(friends, row, row.friendData)
		end
	end
	if canRoute then
		for row in pairs(whoRows) do
			local state = layers[row]
			if row:IsShown() and row.info and (state == nil or (state and not state.hit:IsShown())) then
				self:UpdateRow(friends, row, row.info, true)
			end
		end
	end
end

function FriendMenu:UpdateBrokerRow(row, friend, whisperOnly)
	local friends = BFL:GetModule("FriendsList")
	local state = brokerLayers[row]
	if not friends or not self:IsSupported() or not CanRouteLink() then
		if state then
			state.friend = nil
			HideBrokerLayers(state)
		end
		return
	end
	if state == nil then
		local ok, created = pcall(CreateBrokerLayers, row)
		state = ok and created or false
		brokerLayers[row] = state
		if state then
			rowsByLayer[state.hit] = row
			rowsByLayer[state.catch] = row
			rowsByLayer[state.leftCatch] = row
			rowsByLayer[state.bothCatch] = row
		end
	end
	if not state then return end
	local identity = BFL.FriendActions.Capture(friend)
	if whisperOnly and identity and identity.kind == "wow" and friend.guildIndex then
		-- Keep the native player hyperlink and held-click protection. The
		-- authoritative roster for this contact is the guild.
		identity.kind, identity.guildIndex = "guild", friend.guildIndex
	end
	SetLinkIdentity(state, identity or false)
	if not CanUseLink(state) then HideBrokerLayers(state); return end
	state.friend = nil
	HideBrokerLayers(state)
	LayoutLink(state, row:GetHeight())
	local ok, bound = pcall(BindLink, friends, friend, state.text, true)
	if not ok or not bound then return end

	local level = row:GetFrameLevel()
	state.hit:SetFrameLevel(level + 3)
	SetCatchLevel(state, level + 4)
	state.friend = friend
	state.whisperOnly = whisperOnly
	RefreshBrokerLayer(state)
end

function FriendMenu:GetGamepadWhisperTarget(friend, isCharacterContext, identity)
	local friends = BFL:GetModule("FriendsList")
	if not friends or not friends:IsReadableInviteRecord(friend) or BFL:IsSecret(friend._isMock)
		or friend._isMock or not ChatFrameUtil
	then return false end
	local kind = friends:GetReadableInviteField(friend, "type")
	if (kind ~= "wow" and kind ~= "bnet") or not CanWhisper(friend, isCharacterContext and kind == "wow") then return false end
	local resolved
	if not isCharacterContext then
		if identity == nil then identity = BFL.FriendActions.Capture(friend) end
		resolved = BFL.FriendActions.Resolve(identity)
		if not resolved or identity.kind ~= kind then return false end
	end
	if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
		local restricted = C_ChatInfo.InChatMessagingLockdown()
		if BFL:IsSecret(restricted) or restricted then return false end
	end

	if kind == "wow" and ChatFrameUtil.SendTell then
		local name = isCharacterContext and friends:GetReadableInviteField(friend, "name") or identity and identity.name
		if not SafeName(name) then return false end
		return ChatFrameUtil.SendTell, name
	end
	if kind ~= "bnet" or not ChatFrameUtil.SendBNetTell or not BNet_GetBNetIDAccount
		or not (C_BattleNet and C_BattleNet.GetAccountInfoByID)
	then return false end

	local accountID = identity and identity.id
	if not IsBattleNetAccountID(accountID) then return false end
	local account = resolved
	local name = friends:GetReadableInviteField(account, "accountName")
	local resolvedID = SafeName(name) and BNet_GetBNetIDAccount(name)
	if BFL:IsSecret(resolvedID) or resolvedID ~= accountID then
		-- Blizzard accepts plain BattleTags, but names can be shared.
		local tag = friends:GetReadableInviteField(account, "battleTag")
		if not SafeName(tag) then return false end
		name = tag:match("^(.+)#%d+$")
		resolvedID = SafeName(name) and BNet_GetBNetIDAccount(name)
	end
	if BFL:IsSecret(resolvedID) or resolvedID ~= accountID then return false end
	return ChatFrameUtil.SendBNetTell, name
end

function FriendMenu:OpenGamepadWhisper(friend, isCharacterContext, identity)
	local sendTell, name = self:GetGamepadWhisperTarget(friend, isCharacterContext, identity)
	if not sendTell then return false end
	sendTell(name)
	return true
end

function FriendMenu:UpdateRow(friends, row, friend, isWho)
	if isWho then whoRows[row] = true end
	local state = layers[row]
	if not self:IsSupported() or not CanRouteLink() then
		HideLayers(row, state)
		return
	end
	if state == nil then
		local ok, created = pcall(CreateLayers, row, friends, isWho)
		state = ok and created or false
		layers[row] = state
		if state then
			rowsByLayer[state.hit] = row
			rowsByLayer[state.catch] = row
			rowsByLayer[state.leftCatch] = row
		end
	end
	if not state then return end
	local identity
	if not isWho then
		if row.bflGroupActionUID then identity = row.bflFriendAction or false
		else identity = BFL.FriendActions.Capture(friend) or false end
	end
	SetLinkIdentity(state, identity)
	if not CanUseLink(state) then HideLayers(row, state); return end

	local height = row:GetHeight()
	if height <= 0 then
		HideLayers(row, state)
		return
	end
	LayoutLink(state, height)

	local target = isWho and { type = "wow", name = friend.fullName, _isMock = friend._isMock } or friend
	local ok, bound = pcall(BindLink, friends, target, state.text)
	if not ok or not bound then
		HideLayers(row, state)
		return
	end
	local boundTarget = target.type == "bnet" and target.bnetAccountID or target.name
	local groupKey = row.bflGroupActionKey
	if state.friend ~= friend or state.boundTarget ~= boundTarget or state.groupActionKey ~= groupKey then
		CancelDoubleClick(state)
		state.friend = friend
		state.boundTarget, state.groupActionKey = boundTarget, groupKey
		state.pressedFriend, state.pressedButton = nil, nil
		if row.bflNativeHover then
			RunRowScript(row, "OnLeave")
			RunRowScript(row, "OnEnter")
		end
	end
	local level = row:GetFrameLevel()
	state.hit:SetFrameLevel(level + 3)
	SetCatchLevel(state, level + 4)
	local invite = row.travelPassButton
	if invite and invite:GetFrameLevel() <= level + 4 then
		state.inviteLevel = state.inviteLevel or invite:GetFrameLevel()
		invite:SetFrameLevel(level + 5)
	end
	state.hit:Show()
	UpdateWhisperRouting(friends, state)
end

local function GetFocusedMenuFriend()
	if not CanRouteLink() or not GetMouseFoci then return end
	-- InlineHyperlinkFrameTemplate does not pass an owner to SetItemRef.
	-- Menu population is synchronous, before the menu takes mouse focus.
	local foci = GetMouseFoci()
	local row = foci and rowsByLayer[foci[1]]
	local brokerState = row and brokerLayers[row]
	local state = brokerState or (row and layers[row])
	local friend = state and state.friend
	if not friend or state.who or state.whisperOnly or not state.hit:IsVisible() then return end
	if (not brokerState and row.friendData ~= friend)
		or not BFL.FriendActions.Same(state.identity, BFL.FriendActions.Capture(friend))
		or not CanUseLink(state, true) then return nil, nil, true end
	return row, friend
end

local function PressRegionLink(region, button)
	if BFL:IsSecret(region) then return false end
	local state = region and linkLayers[region]
	if not state and button == "LeftButton" then
		local row = rowsByLayer[region] or region
		state = layers[row]
		-- A pass-through catch can be the only region reported for a native click.
		-- Restrict this route to the row or that exact catch, excluding action buttons.
		if not state or not state.trackDrag or state.activeCatch ~= state.leftCatch
			or (region ~= state.leftCatch and region ~= row) or not state.hit:IsVisible()
		then return false end
	end
	if not state then return false end
	PressLink(state, button)
	return true
end

function FriendMenu:MaskNativeMenuTitle(root, friend, isBNet)
	local streamer = BFL.StreamerMode
	if not streamer then return end
	local title = streamer:GetFriendMenuLabel(friend)
	if not friend and isBNet then
		if not streamer:IsActive() and not streamer.maskBattleTag and not streamer.maskRealID then return end
		-- A native menu can have unreadable context even when the BFL link has focus.
		local _, focused, stale = GetFocusedMenuFriend()
		if stale or (focused and focused.type == "bnet") then title = BFL.L.UNKNOWN end
	end
	if not title then return end
	-- UnitPopup creates its title first and sets the name in an initializer.
	-- Append a display-only initializer, leaving the native whisper context alone.
	for _, element in root:EnumerateElementDescriptions() do
		if element.AddInitializer then
			element:AddInitializer(function(frame)
				if frame.fontString then frame.fontString:SetText(title) end
			end)
		end
		break
	end
end

function FriendMenu:GetMenuFriend(context, isBNet)
	local friends = BFL:GetModule("FriendsList")
	if not friends or not friends:IsReadableInviteRecord(context) then return end
	for _, field in ipairs({ "chatFrame", "ownerFrame", "friendsList" }) do
		local value = context[field]
		if BFL:IsSecret(value) or value ~= nil then return end
	end
	local row, friend, stale = GetFocusedMenuFriend()
	if stale then return nil, nil, true end
	if not friend then return end

	if isBNet and friend.type == "bnet" then
		local id = friends:GetReadableInviteField(context, "bnetIDAccount")
		if type(id) ~= "number" and type(id) ~= "string" then return nil, nil, true end
		id = tonumber(id)
		if not IsBattleNetAccountID(id) or id ~= friends:GetReadableInviteField(friend, "bnetAccountID") then return nil, nil, true end
		local tag = friends:GetReadableInviteField(context, "battleTag")
			or friends:GetReadableInviteField(friends:GetReadableInviteField(context, "accountInfo"), "battleTag")
		local friendTag = friends:GetReadableInviteField(friend, "battleTag")
		if SafeName(tag) and tag ~= friendTag then return nil, nil, true end
		return row, friend
	elseif not isBNet and friend.type == "wow" then
		local name = context.name
		if SafeName(name) then
			local suffix = context.surname
			if BFL:IsSecret(suffix) then return nil, nil, true end
			if not SafeName(suffix) then suffix = context.server end
			if BFL:IsSecret(suffix) then return nil, nil, true end
			if SafeName(suffix) then name = name .. "-" .. suffix end
			if name == friend.name then return row, friend end
			local normalized = BFL.NormalizeWoWFriendName and BFL:NormalizeWoWFriendName(name)
			if normalized and normalized == BFL:NormalizeWoWFriendName(friend.name) then return row, friend end
		end
	end
	return nil, nil, true
end

function FriendMenu:Initialize()
	local streamerChatLink = false
	local events = CreateFrame("Frame")
	dragTracker = events
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("MODIFIER_STATE_CHANGED")
	for _, event in ipairs({ "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_INFO_CHANGED", "BN_DISCONNECTED", "FRIENDLIST_UPDATE" }) do
		events:RegisterEvent(event)
	end
	-- Observe hardware input for the visible button state without owning the click.
	watchesRelease = BFL.Compat.RegisterEvent(events, "GLOBAL_MOUSE_UP")
	if watchesRelease then
		BFL.Compat.RegisterEvent(events, "GLOBAL_MOUSE_DOWN")
		BFL.Compat.RegisterEvent(events, "GLOBAL_REGION_MOUSE_DOWN")
	end
	events:SetScript("OnEvent", function(_, event, ...)
		if event == "GLOBAL_REGION_MOUSE_DOWN" then
			PressRegionLink(...)
			return
		elseif event == "GLOBAL_MOUSE_DOWN" or event == "GLOBAL_MOUSE_UP" then
			UpdateMessagePress(event, ...)
			local button = ...
			if event == "GLOBAL_MOUSE_DOWN" and GetMouseFoci then
				local foci = GetMouseFoci()
				if foci and not PressRegionLink(foci[1], button) then
					-- The lower layers still validate held links, but only the
					-- pressed surface can begin a drag.
					for index = 2, #foci do
						local state = linkLayers[foci[index]]
						if state then PressLink(state, button, true); break end
					end
				end
			elseif event == "GLOBAL_MOUSE_UP" and button then
				if button == "LeftButton" then StopTrackingLinkDrag() end
				local state = heldLinks[button]
				heldLinks[button] = nil
				if state and state.blocked then
					-- The native hyperlink may still be processing this release.
					C_Timer.After(0, function()
						for _, held in pairs(heldLinks) do if held == state then return end end
						state.blocked = nil
						local friends = BFL:GetModule("FriendsList")
						local owner = state.owner
						if friends and layers[owner] == state then
							local friend = owner.friendData
							if owner:IsVisible() and friend then self:UpdateRow(friends, owner, friend) end
						else
							if friends and messageLayers[owner] == state then friends:UpdateSendMessageButton() end
							self:RefreshClickRouting()
						end
					end)
				end
			end
			return
		end
		if event == "PLAYER_REGEN_ENABLED" and prepareAfterCombat then self:OnPlayerLogin() end
		if not self:IsSupported() then return end
		local wasStreamerChatLink = streamerChatLink
		streamerChatLink = IsStreamerChatLinkClick() == true
		self:RefreshClickRouting()
		local friends = BFL:GetModule("FriendsList")
		if friends then
			if (event == "PLAYER_REGEN_ENABLED" or wasStreamerChatLink) and CanRouteLink() then
				friends:RenderDisplay()
			end
			friends:UpdateSendMessageButton()
		end
	end)
end
