-- BetterFriendlist_Tooltip.lua
-- Friend list tooltip: uses Blizzard's native FriendsTooltip (Retail) / FriendsFrameTooltip_Show (Classic)
-- Ensures compatibility with RaiderIO and other addons that hook into FriendsTooltip

local _, BFL = ...

local ShowSafeRetailBNetTooltip
local AddContactMemoryTooltipLines
local ResizeFriendsTooltipForMeasuredLines
local SetPrimaryGameAccountNameAsHeader

local function RaiseNativeFriendsTooltipLayer()
	if BFL.RaiseFriendTooltipLayer and FriendsTooltip then
		BFL.RaiseFriendTooltipLayer(FriendsTooltip)
	end
end

local function AnchorNativeFriendsTooltip(anchorButton)
	if not (FriendsTooltip and anchorButton) then
		return
	end
	FriendsTooltip:ClearAllPoints()
	FriendsTooltip:SetPoint("TOPLEFT", anchorButton, "TOPRIGHT", 0, 0)
end

-- Proxy button for Retail: a real Frame object avoids taint on FriendsTooltip.button
-- Blizzard's FriendsTooltip OnUpdate calls: if self.hasBroadcast then self.button:OnEnter() end
-- so the proxy needs a real :OnEnter() method that re-triggers tooltip population
local proxyButton
if not BFL.IsClassic then
	proxyButton = CreateFrame("Button", nil, UIParent)
	proxyButton:Hide()
	proxyButton:EnableMouse(false)

	proxyButton.OnEnter = function(self)
		if FriendsListButtonMixin and FriendsListButtonMixin.OnEnter then
			if (BFL.HasSecretValues or BFL.IsForever) and self.friendData and self.friendData.type == "bnet" and ShowSafeRetailBNetTooltip then
				ShowSafeRetailBNetTooltip(self, self.anchorButton, self.friendData)
				return
			end

			SetPrimaryGameAccountNameAsHeader(false)
			FriendsListButtonMixin.OnEnter(self)

			-- Re-anchor tooltip to the actual visible button (Blizzard anchored to proxyButton)
			if self.anchorButton then
				AnchorNativeFriendsTooltip(self.anchorButton)
			end

			-- [STREAMER MODE] Override Real ID in header after Blizzard re-populates
			if BFL.StreamerMode and BFL.StreamerMode:IsActive() and self.friendData then
				local FriendsList = BFL:GetModule("FriendsList")
				if FriendsList and FriendsTooltipHeader then
					local safeName = FriendsList:GetDisplayName(self.friendData)
					if safeName then
						FriendsTooltipHeader:SetText(safeName)
					end
				end
			end

			if AddContactMemoryTooltipLines
				and AddContactMemoryTooltipLines(FriendsTooltip, self.friendData)
				and ResizeFriendsTooltipForMeasuredLines then
				ResizeFriendsTooltipForMeasuredLines(FriendsTooltip)
			end
			RaiseNativeFriendsTooltipLayer()
		end
	end

	proxyButton.OnLeave = function()
		-- No-op; leave is handled by BetterFriendsList_Button_OnLeave
	end
end

local function IsSecret(value)
	return BFL and BFL.IsSecret and BFL:IsSecret(value)
end

local function SafeString(value, fallback)
	if IsSecret(value) then
		return fallback
	end
	if value and value ~= "" then
		return value
	end
	return fallback
end

local function SafeBool(value, fallback)
	if IsSecret(value) then
		return fallback or false
	end
	return not not value
end

local function SafeNumber(value, fallback)
	if IsSecret(value) then
		return fallback
	end
	if value ~= nil then
		return value
	end
	return fallback
end

local function SetFontStringColor(fontString, color)
	if not fontString or not color then
		return
	end
	if color.GetRGB then
		fontString:SetTextColor(color:GetRGB())
	else
		fontString:SetTextColor(color.r or 1, color.g or 1, color.b or 1)
	end
end

local function SetTooltipLine(line, anchor, text, yOffset)
	if not line then
		return anchor
	end
	if FriendsFrameTooltip_SetLine then
		return FriendsFrameTooltip_SetLine(line, anchor, text, yOffset)
	end

	line:SetText(text or "")
	if anchor then
		line:SetPoint("TOP", anchor, "BOTTOM", 0, yOffset or 0)
	end
	line:Show()
	return line
end

local function HideTooltipLine(line)
	if line then
		line:SetText("")
		line:Hide()
	end
end

local primaryGameAccountNamePoints
SetPrimaryGameAccountNameAsHeader = function(useAsHeader)
	local line = FriendsTooltipGameAccount1Name
	if not (line and FriendsTooltipHeader) then
		return
	end
	if useAsHeader then
		if not primaryGameAccountNamePoints then
			primaryGameAccountNamePoints = {}
			for index = 1, line:GetNumPoints() do
				primaryGameAccountNamePoints[index] = { line:GetPoint(index) }
			end
		end
		line:ClearAllPoints()
		line:SetPoint(FriendsTooltipHeader:GetPoint(1))
	elseif primaryGameAccountNamePoints then
		line:ClearAllPoints()
		for _, point in ipairs(primaryGameAccountNamePoints) do
			line:SetPoint(unpack(point))
		end
		primaryGameAccountNamePoints = nil
	end
end

local function GetContactMemoryTooltipLines(tooltip)
	if not tooltip then
		return nil
	end
	if not tooltip.ContactMemoryLines then
		tooltip.ContactMemoryLines = {}
	end
	return tooltip.ContactMemoryLines
end

local function HideContactMemoryTooltipLines(tooltip)
	local lines = GetContactMemoryTooltipLines(tooltip)
	if not lines then
		return
	end
	for _, line in ipairs(lines) do
		HideTooltipLine(line)
	end
end

local clockTicker, clockTooltip, clockLine
local function StopFriendClock(tooltip)
	if clockTicker and clockTooltip == tooltip then
		clockTicker:Cancel()
		clockTicker, clockTooltip, clockLine = nil, nil, nil
	end
end

function BFL:HideFriendClockTooltip()
	if clockLine then
		HideTooltipLine(clockLine)
		StopFriendClock(clockTooltip)
	end
end

local function StartFriendClock(tooltip, line, clock, key, initialText)
	if not line or not (C_Timer and C_Timer.NewTicker) then return end
	StopFriendClock(clockTooltip)
	local previous = initialText
	clockTooltip, clockLine = tooltip, line
	local ticker = C_Timer.NewTicker(1, function()
		local text = tooltip:IsShown() and clock:GetTooltipText(key)
		if not text then
			line:SetText("")
			StopFriendClock(tooltip)
		elseif text ~= previous then
			line:SetText(text)
			previous = text
		end
	end)
	clockTicker = ticker
end

local function HideKnownCharacterTooltipLines(tooltip)
	for _, line in ipairs(tooltip and tooltip.KnownCharacterLines or {}) do HideTooltipLine(line) end
end

if FriendsTooltip and FriendsTooltip.HookScript then
	FriendsTooltip:HookScript("OnHide", function(tooltip)
		StopFriendClock(tooltip)
		HideTooltipLine(tooltip.BFLFriendLocalTimeLine)
		HideTooltipLine(tooltip.BFLFriendTypeLine)
		HideContactMemoryTooltipLines(tooltip)
		HideKnownCharacterTooltipLines(tooltip)
	end)
end

local function AddFriendLocalTimeTooltipLine(tooltip, friend, anchor)
	StopFriendClock(tooltip)
	local clock = BFL:GetModule("FriendLocalTime")
	local key = clock and clock:IsEnabled() and clock:GetFriendKey(friend)
	local text = key and clock:GetTooltipText(key)
	local line = tooltip.BFLFriendLocalTimeLine
	if tooltip == FriendsTooltip then
		HideTooltipLine(line)
		if not text then return end
		if not line then
			line = tooltip:CreateFontString(nil, "ARTWORK", "FriendsFont_Small")
			line:SetJustifyH("LEFT")
			line:SetWidth(176)
			tooltip.BFLFriendLocalTimeLine = line
		end
		anchor = SetTooltipLine(line, anchor, text, -4)
	else
		if not text then return end
		tooltip:AddLine(text, 1, 1, 1, true)
		if tooltip.GetName and tooltip:NumLines() > 0 then
			line = _G[tooltip:GetName() .. "TextLeft" .. tooltip:NumLines()]
		end
	end
	StartFriendClock(tooltip, line, clock, key, text)
	if anchor then return anchor end
	return true
end

local function EnsureContactMemoryTooltipLine(tooltip, index, fontObjectName)
	local lines = GetContactMemoryTooltipLines(tooltip)
	if not lines then
		return nil
	end

	local line = lines[index]
	if not line and tooltip.CreateFontString then
		line = tooltip:CreateFontString(nil, "ARTWORK", fontObjectName or "FriendsFont_Small")
		line:SetJustifyH("LEFT")
		line:SetJustifyV("TOP")
		if line.SetWordWrap then
			line:SetWordWrap(true)
		end
		if line.SetNonSpaceWrap then
			line:SetNonSpaceWrap(true)
		end
		lines[index] = line
	end

	if line then
		local fontObject = fontObjectName and _G[fontObjectName]
		if fontObject and line.SetFontObject then
			line:SetFontObject(fontObject)
		end
		line:SetWidth(176)
	end
	return line
end

local function GetLastFriendsTooltipAnchor()
	local candidates = {
		FriendsTooltipGameAccountMany,
	}

	for index = FRIENDS_TOOLTIP_MAX_GAME_ACCOUNTS or 4, 2, -1 do
		candidates[#candidates + 1] = _G["FriendsTooltipGameAccount" .. index .. "Info"]
		candidates[#candidates + 1] = _G["FriendsTooltipGameAccount" .. index .. "Name"]
	end

	candidates[#candidates + 1] = FriendsTooltipOtherGameAccounts
	candidates[#candidates + 1] = FriendsTooltipLastOnline
	candidates[#candidates + 1] = FriendsTooltipBroadcastText
	candidates[#candidates + 1] = FriendsTooltipNoteText
	candidates[#candidates + 1] = FriendsTooltipGameAccount1Info
	candidates[#candidates + 1] = FriendsTooltipGameAccount1Name
	candidates[#candidates + 1] = FriendsTooltipHeader

	for _, line in ipairs(candidates) do
		if line and line.IsShown and line:IsShown() then
			return line
		end
	end
	return FriendsTooltipHeader
end

local function SetContactMemoryTooltipLine(line, anchor, text, yOffset, r, g, b)
	if not line then
		return anchor
	end
	line:ClearAllPoints()
	line:SetTextColor(r or 1, g or 1, b or 1)
	return SetTooltipLine(line, anchor or GetLastFriendsTooltipAnchor(), text, yOffset)
end

ResizeFriendsTooltipForMeasuredLines = function(tooltip)
	if not (tooltip and tooltip.SetHeight and tooltip.SetWidth) then
		return
	end
	local margin = FRIENDS_TOOLTIP_MARGIN_WIDTH or 12
	local maxWidth = FRIENDS_TOOLTIP_MAX_WIDTH or 320
	tooltip:SetHeight((tooltip.height or tooltip:GetHeight() or 0) + margin)
	tooltip:SetWidth(math.min(maxWidth, (tooltip.maxWidth or tooltip:GetWidth() or 0) + margin))
end

local function AddContactMemoryFriendsTooltipLines(tooltip, friendData, anchor)
	local ContactMemory = BFL:GetModule("ContactMemory")
	HideContactMemoryTooltipLines(tooltip)
	if not (ContactMemory and ContactMemory.GetTooltipSummaryForFriend) then
		return nil
	end

	local summary = ContactMemory:GetTooltipSummaryForFriend(friendData)
	if not summary then
		return nil
	end

	anchor = anchor or GetLastFriendsTooltipAnchor()
	local lineIndex = 1
	local title = EnsureContactMemoryTooltipLine(tooltip, lineIndex, "FriendsFont_Normal")
	anchor = SetContactMemoryTooltipLine(title, anchor, summary.title, -8, 1, 0.82, 0)

	if summary.tagsText then
		lineIndex = lineIndex + 1
		local tags = EnsureContactMemoryTooltipLine(tooltip, lineIndex, "FriendsFont_Small")
		anchor = SetContactMemoryTooltipLine(tags, anchor, summary.tagsText, -2, 0.50, 0.78, 1.00)
	end

	if summary.note then
		lineIndex = lineIndex + 1
		local note = EnsureContactMemoryTooltipLine(tooltip, lineIndex, "FriendsFont_Small")
		anchor = SetContactMemoryTooltipLine(note, anchor, summary.note, -2, 1, 1, 1)
	end

	local lines = GetContactMemoryTooltipLines(tooltip)
	for index = lineIndex + 1, #(lines or {}) do
		HideTooltipLine(lines[index])
	end

	return anchor
end

local function GetSafeLastOnlineText(lastOnlineTime)
	lastOnlineTime = SafeNumber(lastOnlineTime, 0) or 0
	if lastOnlineTime == 0 or (HasTimePassed and HasTimePassed(lastOnlineTime, SECONDS_PER_YEAR)) then
		return FRIENDS_LIST_OFFLINE or ""
	end
	if FriendsFrame_GetLastOnline and BNET_LAST_ONLINE_TIME then
		return string.format(BNET_LAST_ONLINE_TIME, FriendsFrame_GetLastOnline(lastOnlineTime))
	end
	return FRIENDS_LIST_OFFLINE or ""
end

local regionNames = {
	[1] = NORTH_AMERICA,
	[2] = KOREA,
	[3] = EUROPE,
	[4] = TAIWAN,
	[5] = CHINA,
}

local function GetGameAccountField(gameAccountInfo, field, fallback)
	if not gameAccountInfo then
		return fallback
	end
	local value = gameAccountInfo[field]
	if IsSecret(value) then
		return fallback
	end
	if value == nil then
		return fallback
	end
	return value
end

local function GetPrimaryGameAccount(friendData)
	local account = friendData and friendData.gameAccountInfo
	if BFL.IsReadableGameAccountInfo(account) then return account end
end

local function GetSafeDisplayName(friendData)
	if BFL.StreamerMode and BFL.StreamerMode:IsActive() then
		local friends = BFL:GetModule("FriendsList")
		return friends and friends:GetDisplayName(friendData) or UNKNOWN or "Unknown"
	end
	local privacy = BFL.StreamerMode
	if privacy and privacy.GetDisplayAccountName then
		return privacy:GetDisplayAccountName(friendData.accountName, friendData.battleTag, friendData.friendLevel)
	end
	if BFL.GetSafeAccountName then
		return BFL:GetSafeAccountName(SafeString(friendData.accountName, nil), SafeString(friendData.battleTag, nil))
	end

	return SafeString(friendData.accountName, nil) or SafeString(friendData.battleTag, nil) or UNKNOWN or "Unknown"
end

local function GetSafeFormattedCharacterName(characterName, battleTag, clientProgram, timerunningSeasonID)
	characterName = SafeString(characterName, "")
	battleTag = SafeString(battleTag, nil)
	clientProgram = SafeString(clientProgram, nil)
	if clientProgram and clientProgram ~= (BNET_CLIENT_WOW or "WoW")
		and (characterName == clientProgram or characterName == BFL.GetGameName(clientProgram)) then
		characterName = ""
	end
	timerunningSeasonID = SafeNumber(timerunningSeasonID, nil)
	if FriendsFrame_GetFormattedCharacterName then
		local ok, result = pcall(FriendsFrame_GetFormattedCharacterName, characterName, battleTag, clientProgram, timerunningSeasonID)
		if ok and result then
			return result
		end
	end
	return characterName
end

local function ShouldUseClassColorNames()
	if BetterFriendlistDB and BetterFriendlistDB.colorClassNames ~= nil then
		return BetterFriendlistDB.colorClassNames and true or false
	end
	return true
end

local function GetClassColorForGameAccount(gameAccountInfo)
	if not ShouldUseClassColorNames() or not BFL.ClassUtils then
		return nil
	end
	local classFile = BFL.ClassUtils:GetClassFileForFriend(gameAccountInfo)
	return BFL.ClassUtils:GetClassColorByFile(classFile)
end

local function ClassColorTextForGameAccount(gameAccountInfo, text)
	text = SafeString(text, "")
	if text == "" then
		return text
	end

	local classColor = GetClassColorForGameAccount(gameAccountInfo)
	if classColor then
		if classColor.WrapTextInColorCode then
			return classColor:WrapTextInColorCode(text)
		end
		if classColor.colorStr then
			return "|c" .. classColor.colorStr .. text .. "|r"
		end
		return "|c" .. BFL.ClassUtils:GetClassColorHex(gameAccountInfo) .. text .. "|r"
	end

	return text
end

local function CanSafelyCooperateWithGameAccount(gameAccountInfo)
	local realmID = SafeNumber(GetGameAccountField(gameAccountInfo, "realmID", nil), nil)
	local factionName = SafeString(GetGameAccountField(gameAccountInfo, "factionName", nil), nil)
	return realmID and realmID > 0 and factionName == playerFactionGroup
end

local function ShouldSafeGameAccountShowRichPresence(gameAccountInfo)
	local clientProgram = SafeString(GetGameAccountField(gameAccountInfo, "clientProgram", nil), nil)
	local wowProjectID = SafeNumber(GetGameAccountField(gameAccountInfo, "wowProjectID", nil), nil)
	local factionName = SafeString(GetGameAccountField(gameAccountInfo, "factionName", nil), nil)
	local realmID = SafeNumber(GetGameAccountField(gameAccountInfo, "realmID", nil), nil)
	local areaName = SafeString(GetGameAccountField(gameAccountInfo, "areaName", nil), nil)
	if clientProgram ~= BNET_CLIENT_WOW or wowProjectID ~= WOW_PROJECT_ID then
		return true
	end
	if WOW_PROJECT_ID == WOW_PROJECT_CLASSIC and (factionName ~= playerFactionGroup or realmID ~= playerRealmID) then
		return true
	end
	return not areaName
end

local function FormatGameAccountAreaAndRuleset(area, ruleset)
	if ruleset == "" then return area end
	local detail = BFL.L.RULESET_LABEL .. " " .. ruleset
	return area ~= "" and (area .. "\n" .. detail) or detail
end

local function GetGameTooltipText(client, account, hideActivity)
	local label = BFL.GetGameName(client) or BFL.L.UNKNOWN_GAME
	local activity = not hideActivity and BFL.GetGameActivity(account)
	return label, activity ~= label and activity or nil
end

local function GetSafeGameAccountPresence(gameAccountInfo, hideActivity)
	local client = GetGameAccountField(gameAccountInfo, "clientProgram")
	if client ~= (BNET_CLIENT_WOW or "WoW") then
		local label, activity = GetGameTooltipText(client, gameAccountInfo, hideActivity)
		return activity and (label .. "\n" .. activity) or label
	end
	local activity = BFL.GetTaleboundActivity and BFL.GetTaleboundActivity(gameAccountInfo)
	if activity then return activity end
	local presence = not hideActivity and BFL.GetGameActivity(gameAccountInfo) or ""
	if not BFL.IsWoWAccountRulesetLocation(gameAccountInfo) then
		return presence ~= "" and presence or GetGameAccountField(gameAccountInfo, "areaName", "")
	end
	local location, _, realmEvidence, presenceArea = BFL.GetWoWAccountLocation(gameAccountInfo)
	if presenceArea then
		local area = SafeString(GetGameAccountField(gameAccountInfo, "areaName", nil), presenceArea)
		return FormatGameAccountAreaAndRuleset(area ~= "" and area or presenceArea, location)
	end
	local replaced = 0
	for _, realm in ipairs({
		SafeString(GetGameAccountField(gameAccountInfo, "realmDisplayName", nil), ""),
		SafeString(GetGameAccountField(gameAccountInfo, "realmName", nil), ""),
		SafeString(realmEvidence, ""),
	}) do
		if realm ~= "" then
			local pattern = realm:gsub(".", function(character)
				if character:match("%a") then return "[" .. character:lower() .. character:upper() .. "]" end
				return character:match("%w") and character or ("%" .. character)
			end)
			local count
			presence, count = presence:gsub(pattern, function() return location end)
			replaced = replaced + count
		end
	end
	presence = presence:gsub("%s+%-%s*$", ""):gsub("^%s*%-%s*", "")
	if location ~= "" and replaced == 0 then
		presence = presence ~= "" and (presence .. " - " .. location) or location
	end
	return presence
end

local function GetSafeGameAccountAreaAndRuleset(gameAccountInfo)
	local activity = BFL.GetTaleboundActivity and BFL.GetTaleboundActivity(gameAccountInfo)
	if activity then return activity end
	local location, _, _, presenceArea = BFL.GetWoWAccountLocation(gameAccountInfo)
	local area = SafeString(GetGameAccountField(gameAccountInfo, "areaName", nil), "")
	if area == "" then area = presenceArea or UNKNOWN or "" end
	return FormatGameAccountAreaAndRuleset(area, location)
end

-- Retail's ChrRaces names for the two Forever Skyborne variants.
local FOREVER_RACE_PLACEHOLDER_KEYS = {
	["TBD NPC Race 1"] = "FRIEND_TOOLTIP_RACE_HIGH_ORDER_SKYBORNE",
	["TBD NPC Race 2"] = "FRIEND_TOOLTIP_RACE_WINDSHAPER_SKYBORNE",
}

local function GetSkyborneRaceLabel(account, race, isForeverAccount)
	if not BFL.IsMainline or BFL.IsForever then return end
	local key = FOREVER_RACE_PLACEHOLDER_KEYS[race]
	if key and (isForeverAccount == true or (isForeverAccount == nil and BFL.IsWoWAccountRulesetLocation(account))) then
		return BFL.L[key]
	end
end

local function GetSafeGameAccountCharacterLine(gameAccountInfo, raceName)
	local characterName = SafeString(GetGameAccountField(gameAccountInfo, "characterName", nil), UNKNOWN or "")
	local characterLevel = SafeNumber(GetGameAccountField(gameAccountInfo, "characterLevel", nil), 0)
	local className = SafeString(GetGameAccountField(gameAccountInfo, "className", nil), UNKNOWN or "")
	local coloredCharacterName = ClassColorTextForGameAccount(gameAccountInfo, characterName)
	local text
	if CanSafelyCooperateWithGameAccount(gameAccountInfo) then
		text = string.format(FRIENDS_TOOLTIP_WOW_TOON_TEMPLATE, coloredCharacterName, characterLevel, raceName, className)
	else
		text = string.format(
			FRIENDS_TOOLTIP_WOW_TOON_TEMPLATE,
			coloredCharacterName .. (CANNOT_COOPERATE_LABEL or ""),
			characterLevel,
			raceName,
			className
		)
	end
	if SafeNumber(GetGameAccountField(gameAccountInfo, "timerunningSeasonID", nil), nil) and TimerunningUtil and TimerunningUtil.AddSmallIcon then
		text = TimerunningUtil.AddSmallIcon(text)
	end
	return text
end

local function BuildGameAccountIconPrefix(clientProgram, subIcon)
	clientProgram = SafeString(clientProgram, nil)
	if BFL.GetClientProgramIconPrefix then
		return BFL.GetClientProgramIconPrefix(clientProgram, 32, subIcon)
	end
	return ""
end

local function AddKnownCharacterFriendsTooltipLines(tooltip, friendData, anchor)
	HideKnownCharacterTooltipLines(tooltip)
	local KnownCharacters = BFL:GetModule("KnownCharacters")
	local lines = KnownCharacters and KnownCharacters:GetTooltipLines(friendData)
	if not lines then return nil end
	tooltip.KnownCharacterLines = tooltip.KnownCharacterLines or {}
	for index, text in ipairs(lines) do
		local line = tooltip.KnownCharacterLines[index]
		if not line then
			line = tooltip:CreateFontString(nil, "ARTWORK", index == 1 and "FriendsFont_Normal" or "FriendsFont_Small")
			line:SetJustifyH("LEFT"); line:SetJustifyV("TOP")
			line:SetWordWrap(true)
			if line.SetNonSpaceWrap then line:SetNonSpaceWrap(true) end
			line:SetWidth(176)
			tooltip.KnownCharacterLines[index] = line
		end
		anchor = SetContactMemoryTooltipLine(line, anchor or GetLastFriendsTooltipAnchor(), text,
			index == 1 and -8 or -2, 1, index == 1 and 0.82 or 1, index == 1 and 0 or 1)
	end
	return anchor
end

AddContactMemoryTooltipLines = function(tooltip, friendData, anchor)
	local ContactMemory = BFL:GetModule("ContactMemory")
	local label = friendData and friendData.type == "bnet" and BFL.GetBNetFriendLevelLabel
		and BFL.GetBNetFriendLevelLabel(friendData.friendLevel)
	label = label or nil
	if tooltip and tooltip == FriendsTooltip then
		-- Addon-owned text only: do not replace native scripts, methods or data.
		if not tooltip.BFLFriendTypeLine and label and tooltip.CreateFontString then
			tooltip.BFLFriendTypeLine = tooltip:CreateFontString(nil, "ARTWORK", "FriendsFont_Small")
			tooltip.BFLFriendTypeLine:SetJustifyH("LEFT")
		end
		local line = tooltip.BFLFriendTypeLine
		if line then
			HideTooltipLine(line)
			if label then
				line:ClearAllPoints()
				line:SetWidth(176)
				line:SetTextColor(0.6, 0.6, 0.6)
				anchor = SetTooltipLine(line, anchor or GetLastFriendsTooltipAnchor(), label, -6)
			end
		end
		local clockAnchor = AddFriendLocalTimeTooltipLine(tooltip, friendData, anchor or GetLastFriendsTooltipAnchor())
		local memoryAnchor = AddContactMemoryFriendsTooltipLines(tooltip, friendData, clockAnchor or anchor)
		return AddKnownCharacterFriendsTooltipLines(tooltip, friendData, memoryAnchor or clockAnchor or anchor)
			or memoryAnchor or clockAnchor or (label and anchor)
	end
	if label and tooltip and tooltip.AddLine then tooltip:AddLine(label, 0.6, 0.6, 0.6) end
	local added = AddFriendLocalTimeTooltipLine(tooltip, friendData) or label ~= nil and label ~= false
	if ContactMemory and ContactMemory.AddTooltipLinesForFriend then
		added = ContactMemory:AddTooltipLinesForFriend(tooltip, friendData) or added
	end
	local KnownCharacters = BFL:GetModule("KnownCharacters")
	if KnownCharacters then added = KnownCharacters:AddTooltipLines(tooltip, friendData) or added end
	return added
end

ShowSafeRetailBNetTooltip = function(button, anchorButton, friendData)
	local tooltip = FriendsTooltip
	if not tooltip or not friendData then
		return
	end

	tooltip:SetParent(UIParent)
	tooltip.height = 0
	tooltip.maxWidth = 0
	tooltip.hasBroadcast = nil

	local text
	local numGameAccounts = 0
	local private = BFL.StreamerMode and BFL.StreamerMode:IsActive()
	local tagMasked = BFL.StreamerMode and BFL.StreamerMode.IsBattleTagMasked and BFL.StreamerMode:IsBattleTagMasked()
	local battleTag = not private and not tagMasked and SafeString(friendData.battleTag, nil) or nil
	local primarySnapshot = GetPrimaryGameAccount(friendData)
	local list = BFL:GetModule("FriendsList")
	local connected = SafeBool(friendData.connected, false)
	local hideActivity = not connected or BFL.ShouldHideGameActivity(friendData.friendLevel)
	local gameAccountInfo = connected and list and list.GetGameAccountDetails
		and list:GetGameAccountDetails(friendData, primarySnapshot) or primarySnapshot
	local isTitleFriend = BFL.IsTitleFriend and BFL.IsTitleFriend(friendData)
	local titleAccountName = not private and BetterFriendlistDB and BetterFriendlistDB.showTitleFriendAccountName == true
		and BFL.GetTitleFriendAccountName(friendData)
	local activeAccount = connected and BFL.CanShowGameAccount(gameAccountInfo)
	local showGameAccount = activeAccount and GetGameAccountField(gameAccountInfo, "gameAccountID", nil)
		and (not isTitleFriend or SafeString(GetGameAccountField(gameAccountInfo, "characterName", nil), nil))
	local showTitleCharacter = not private and not titleAccountName and isTitleFriend and showGameAccount

	-- The compact Title Friend layout promotes the character into the header slot.
	SetPrimaryGameAccountNameAsHeader(showTitleCharacter)
	local anchor
	if showTitleCharacter then
		HideTooltipLine(FriendsTooltipHeader)
	else
		anchor = SetTooltipLine(FriendsTooltipHeader, nil, titleAccountName or GetSafeDisplayName(friendData))
		SetFontStringColor(FriendsTooltipHeader, connected and FRIENDS_BNET_NAME_COLOR or FRIENDS_GRAY_COLOR)
	end

	if showGameAccount then
		local originalRace = SafeString(GetGameAccountField(gameAccountInfo, "raceName", nil), UNKNOWN or "")
		local skyborne = GetSkyborneRaceLabel(gameAccountInfo, originalRace)
		if not skyborne and ShouldSafeGameAccountShowRichPresence(gameAccountInfo) then
			local characterName = GetSafeFormattedCharacterName(
				GetGameAccountField(gameAccountInfo, "characterName", nil),
				battleTag,
				GetGameAccountField(gameAccountInfo, "clientProgram", nil),
				GetGameAccountField(gameAccountInfo, "timerunningSeasonID", nil)
			)
			characterName = ClassColorTextForGameAccount(gameAccountInfo, characterName)
			SetTooltipLine(FriendsTooltipGameAccount1Name, nil, characterName)
			anchor = SetTooltipLine(
				FriendsTooltipGameAccount1Info,
				nil,
				GetSafeGameAccountPresence(gameAccountInfo, hideActivity),
				-4
			)
		else
			SetTooltipLine(FriendsTooltipGameAccount1Name, nil, GetSafeGameAccountCharacterLine(gameAccountInfo, skyborne or originalRace))
			local areaName = SafeString(GetGameAccountField(gameAccountInfo, "areaName", nil), UNKNOWN or "")
			if BFL.IsWoWAccountRulesetLocation(gameAccountInfo) then
				anchor = SetTooltipLine(FriendsTooltipGameAccount1Info, nil, GetSafeGameAccountAreaAndRuleset(gameAccountInfo), -4)
			elseif SafeBool(GetGameAccountField(gameAccountInfo, "isInCurrentRegion", nil), false) then
				local realmName = BFL.GetWoWAccountLocation(gameAccountInfo)
				anchor = SetTooltipLine(FriendsTooltipGameAccount1Info, nil, BNET_FRIEND_TOOLTIP_ZONE_AND_REALM:format(areaName, realmName), -4)
			else
				local regionID = SafeNumber(GetGameAccountField(gameAccountInfo, "regionID", nil), nil)
				local regionNameString = regionNames[regionID] or UNKNOWN or ""
				anchor = SetTooltipLine(FriendsTooltipGameAccount1Info, nil, BNET_FRIEND_TOOLTIP_ZONE_AND_REGION:format(areaName, regionNameString), -4)
			end
		end
	else
		HideTooltipLine(FriendsTooltipGameAccount1Name)
		HideTooltipLine(FriendsTooltipGameAccount1Info)
	end

	local note = not private and SafeString(friendData.note or friendData.notes, "") or ""
	if note ~= "" then
		FriendsTooltipNoteIcon:Show()
		anchor = SetTooltipLine(FriendsTooltipNoteText, anchor, note, -8)
	else
		FriendsTooltipNoteIcon:Hide()
		HideTooltipLine(FriendsTooltipNoteText)
	end

	-- Retail 12.2 removed both broadcast widgets, even when the account still has a status.
	local broadcastIcon, broadcastText = FriendsTooltipBroadcastIcon, FriendsTooltipBroadcastText
	local customMessage = broadcastIcon and broadcastText and not private and SafeString(friendData.customMessage, "") or ""
	if customMessage ~= "" then
		broadcastIcon:Show()
		local customMessageTime = SafeNumber(friendData.customMessageTime, 0) or 0
		if customMessageTime ~= 0 and BNET_BROADCAST_SENT_TIME and FriendsFrame_GetLastOnline
			and (not HasTimePassed or not HasTimePassed(customMessageTime, SECONDS_PER_YEAR)) then
			local lastOnlineText = FriendsFrame_GetLastOnline(customMessageTime) or ""
			customMessage = customMessage
				.. "|n"
				.. (FRIENDS_BROADCAST_TIME_COLOR_CODE or "")
				.. string.format(BNET_BROADCAST_SENT_TIME, lastOnlineText .. (FONT_COLOR_CODE_CLOSE or ""))
		end
		anchor = SetTooltipLine(broadcastText, anchor, customMessage, -8)
		tooltip.hasBroadcast = true
	else
		if broadcastIcon then broadcastIcon:Hide() end
		HideTooltipLine(broadcastText)
	end

	if activeAccount then
		HideTooltipLine(FriendsTooltipLastOnline)
		numGameAccounts = SafeNumber(friendData.totalGameAccounts, SafeNumber(friendData.numGameAccounts, 0)) or 0
	else
		text = GetSafeLastOnlineText(friendData.lastOnlineTime)
		anchor = SetTooltipLine(FriendsTooltipLastOnline, anchor, text, -4)
	end

	local gameAccountIndex = 1
	local gameAccounts = friendData.gameAccounts
	if numGameAccounts > 1 and BFL.IsReadableGameAccountInfo(gameAccounts) then
		local headerSet = false
		local playerFaction = SafeString(UnitFactionGroup and UnitFactionGroup("player"), nil)
		local playerRealm = GetRealmName and GetRealmName()
		local focusedSnapshot = BFL.IsReadableGameAccountInfo(friendData.originalGameAccountInfo)
			and friendData.originalGameAccountInfo or primarySnapshot
		local focusedID = SafeNumber(GetGameAccountField(focusedSnapshot, "gameAccountID"), nil)
		local primaryID = SafeNumber(GetGameAccountField(primarySnapshot, "gameAccountID"), nil)
		for _, snapshot in ipairs(gameAccounts) do
			local readable = BFL.IsReadableGameAccountInfo(snapshot)
			local id = readable and SafeNumber(GetGameAccountField(snapshot, "gameAccountID"), nil)
			local client = readable and SafeString(GetGameAccountField(snapshot, "clientProgram"), nil)
			local skip = not client or snapshot == primarySnapshot or (id ~= nil and (id == primaryID or id == focusedID))
				or not BFL.CanShowGameAccount(snapshot)
			local otherGameAccountInfo
			if not skip and client ~= BNET_CLIENT_APP and client ~= BNET_CLIENT_CLNT then
				otherGameAccountInfo = list and list.GetGameAccountDetails and list:GetGameAccountDetails(friendData, snapshot) or snapshot
			end
			local hasFocus = SafeBool(GetGameAccountField(otherGameAccountInfo, "hasFocus"), false)
			if BFL.CanShowGameAccount(otherGameAccountInfo) and not hasFocus then
				local clientProgram = client
				local areaName = SafeString(GetGameAccountField(otherGameAccountInfo, "areaName", nil), UNKNOWN or "")
				local gameText

				if not headerSet then
					SetTooltipLine(FriendsTooltipOtherGameAccounts, anchor, nil, -8)
					headerSet = true
				end
				gameAccountIndex = gameAccountIndex + 1
				if gameAccountIndex > (FRIENDS_TOOLTIP_MAX_GAME_ACCOUNTS or 4) then
					break
				end

				local characterNameString = _G["FriendsTooltipGameAccount" .. gameAccountIndex .. "Name"]
				local gameAccountInfoString = _G["FriendsTooltipGameAccount" .. gameAccountIndex .. "Info"]
				text = BuildGameAccountIconPrefix(clientProgram, GetGameAccountField(otherGameAccountInfo, "subIcon", nil))
				local originalRace = SafeString(GetGameAccountField(otherGameAccountInfo, "raceName", nil), UNKNOWN or "")
				local skyborne = GetSkyborneRaceLabel(otherGameAccountInfo, originalRace)
				if clientProgram == BNET_CLIENT_WOW and (skyborne
					or SafeNumber(GetGameAccountField(otherGameAccountInfo, "wowProjectID", nil), nil) == WOW_PROJECT_ID) then
					local characterName = SafeString(GetGameAccountField(otherGameAccountInfo, "characterName", nil), UNKNOWN or "")
					local characterLevel = SafeNumber(GetGameAccountField(otherGameAccountInfo, "characterLevel", nil), 0)
					local className = SafeString(GetGameAccountField(otherGameAccountInfo, "className", nil), UNKNOWN or "")
					local factionName = SafeString(GetGameAccountField(otherGameAccountInfo, "factionName", nil), nil)
					local coloredCharacterName = ClassColorTextForGameAccount(otherGameAccountInfo, characterName)
					if (playerFaction and factionName and playerFaction ~= factionName)
						or BFL.Compat.IsBNetGameAccountOnSameRealm(otherGameAccountInfo, playerRealm) == false
					then
						coloredCharacterName = coloredCharacterName .. (CANNOT_COOPERATE_LABEL or "")
					end
					text = text .. string.format(FRIENDS_TOOLTIP_WOW_TOON_TEMPLATE, coloredCharacterName, characterLevel, skyborne or originalRace, className)
					gameText = BFL.IsWoWAccountRulesetLocation(otherGameAccountInfo)
						and GetSafeGameAccountAreaAndRuleset(otherGameAccountInfo) or areaName
				else
					gameText = GetSafeGameAccountPresence(otherGameAccountInfo, hideActivity)
					local characterName = ""
					if SafeBool(GetGameAccountField(otherGameAccountInfo, "isOnline", nil), false) then
						characterName = GetSafeFormattedCharacterName(
							GetGameAccountField(otherGameAccountInfo, "characterName", nil),
							battleTag,
							clientProgram,
							GetGameAccountField(otherGameAccountInfo, "timerunningSeasonID", nil)
						)
						characterName = ClassColorTextForGameAccount(otherGameAccountInfo, characterName)
					end
					text = text .. characterName
				end
				SetTooltipLine(characterNameString, nil, text)
				SetTooltipLine(gameAccountInfoString, nil, gameText)
			end
		end
		if not headerSet then
			HideTooltipLine(FriendsTooltipOtherGameAccounts)
		end
	else
		HideTooltipLine(FriendsTooltipOtherGameAccounts)
	end

	for i = gameAccountIndex + 1, FRIENDS_TOOLTIP_MAX_GAME_ACCOUNTS or 4 do
		HideTooltipLine(_G["FriendsTooltipGameAccount" .. i .. "Name"])
		HideTooltipLine(_G["FriendsTooltipGameAccount" .. i .. "Info"])
	end
	if numGameAccounts > (FRIENDS_TOOLTIP_MAX_GAME_ACCOUNTS or 4) then
		SetTooltipLine(
			FriendsTooltipGameAccountMany,
			nil,
			string.format(FRIENDS_TOOLTIP_TOO_MANY_CHARACTERS, numGameAccounts - (FRIENDS_TOOLTIP_MAX_GAME_ACCOUNTS or 4)),
			0
		)
	else
		HideTooltipLine(FriendsTooltipGameAccountMany)
	end

	anchor = AddContactMemoryTooltipLines(tooltip, friendData) or anchor
	tooltip.button = button
	AnchorNativeFriendsTooltip(anchorButton or button)
	tooltip:SetHeight((tooltip.height or 0) + (FRIENDS_TOOLTIP_MARGIN_WIDTH or 16))
	tooltip:SetWidth(math.min(FRIENDS_TOOLTIP_MAX_WIDTH or 320, (tooltip.maxWidth or 0) + (FRIENDS_TOOLTIP_MARGIN_WIDTH or 16)))
	tooltip:Show()
	RaiseNativeFriendsTooltipLayer()
end

-- Helper: Apply StreamerMode header override
local function ApplyStreamerModeOverride(friendData)
	if BFL.StreamerMode and BFL.StreamerMode:IsActive() and friendData then
		local FriendsList = BFL:GetModule("FriendsList")
		if FriendsList and FriendsTooltipHeader then
			local safeName = FriendsList:GetDisplayName(friendData)
			if safeName then
				FriendsTooltipHeader:SetText(safeName)
			end
		end
	end
end

local function RefreshFriendsTooltipAdditions(tooltip, friendData)
	if not tooltip then
		return false
	end

	ApplyStreamerModeOverride(friendData)
	if AddContactMemoryTooltipLines and AddContactMemoryTooltipLines(tooltip, friendData) then
		if ResizeFriendsTooltipForMeasuredLines then
			ResizeFriendsTooltipForMeasuredLines(tooltip)
		end
		return true
	end

	return false
end

local ClassicFriendsTooltipHooked = false

local function EnsureClassicFriendsTooltipHook()
	if ClassicFriendsTooltipHooked or not BFL.IsClassic or not hooksecurefunc or not FriendsFrameTooltip_Show then
		return
	end

	local ok = pcall(hooksecurefunc, "FriendsFrameTooltip_Show", function(button)
		if not FriendsTooltip then
			return
		end
		if button and button.friendData then
			RefreshFriendsTooltipAdditions(FriendsTooltip, button.friendData)
		else
			StopFriendClock(FriendsTooltip)
			HideTooltipLine(FriendsTooltip.BFLFriendLocalTimeLine)
			HideContactMemoryTooltipLines(FriendsTooltip)
			HideTooltipLine(FriendsTooltip.BFLFriendTypeLine)
			HideKnownCharacterTooltipLines(FriendsTooltip)
		end
	end)

	ClassicFriendsTooltipHooked = ok and true or false
end

EnsureClassicFriendsTooltipHook()

local function ReadModernField(record, key, kind)
	if IsSecret(record) or type(record) ~= "table" or (issecrettable and issecrettable(record)) then return nil end
	local value = record[key]
	if IsSecret(value) or type(value) ~= kind then return nil end
	if kind == "table" and issecrettable and issecrettable(value) then return nil end
	if kind == "string" and value == "" then return nil end
	if kind == "number" and (value ~= value or value == math.huge or value == -math.huge) then return nil end
	return value
end

local function AddModernSeparator(tooltip)
	if SocialUIUtil and SocialUIUtil.AddSeparatorToTooltip and tooltip.AddTexture then
		SocialUIUtil.AddSeparatorToTooltip(tooltip)
	else
		tooltip:AddLine(" ")
	end
end

local function AddModernText(tooltip, text, color)
	if not text or text == "" then return end
	color = color or HIGHLIGHT_FONT_COLOR
	tooltip:AddLine(text, color.r, color.g, color.b, true)
end

local function WithTooltipIcon(text, icon)
	return icon and icon ~= "" and (icon .. " " .. text) or text
end

local TOOLTIP_MUTED = { r = .69, g = .74, b = .82 }
local TOOLTIP_ACCOUNT = { r = .51, g = .77, b = 1 }
local TOOLTIP_DANGER = { r = 1, g = .42, b = .38 }
local ARCHON_BRAND = { r = 45 / 255, g = 169 / 255, b = 200 / 255 }
local ARCHON_PERCENTILE_COLORS = {
	{ 99.95, "ffe5cc80" }, { 99, "ffe268a8" }, { 95, "ffff8000" },
	{ 75, "ffa335ee" }, { 50, "ff0070ff" }, { 25, "ff1eff00" }, { 0, "ff9b9a9a" },
}
local RAID_DIFFICULTIES = { PLAYER_DIFFICULTY1, PLAYER_DIFFICULTY2, PLAYER_DIFFICULTY6 }
local RAIDER_DIFFICULTY_COLORS = { "ff1eff00", "ff0070dd", "ffa335ee" }
-- Archon uses Warcraft Logs difficulty IDs; Raider.IO uses its own ordinals.
local ARCHON_RAID_DIFFICULTIES = { [3] = PLAYER_DIFFICULTY1, [4] = PLAYER_DIFFICULTY2, [5] = PLAYER_DIFFICULTY6 }

local function GetModernProfileIdentity(friend, account)
	if ReadModernField(friend, "_isMock", "boolean") then return end
	local friendType = ReadModernField(friend, "type", "string")
	if friendType == "bnet" then
		if ReadModernField(account, "clientProgram", "string") ~= (BNET_CLIENT_WOW or "WoW")
			or not WOW_PROJECT_ID or ReadModernField(account, "wowProjectID", "number") ~= WOW_PROJECT_ID
			or ReadModernField(account, "isOnline", "boolean") ~= true
			or IsSecret(account.isInCurrentRegion) or IsSecret(account.hasRealmInfo)
			or ReadModernField(account, "isInCurrentRegion", "boolean") == false
			or ReadModernField(account, "hasRealmInfo", "boolean") == false
		then return end
		return ReadModernField(account, "characterName", "string"),
			ReadModernField(account, "realmName", "string") or ReadModernField(account, "realmDisplayName", "string")
	end
	if friendType ~= "wow" then return end
	local name = ReadModernField(friend, "name", "string")
	if not name then return end
	local realm = ReadModernField(friend, "realmName", "string")
	if BFL.AreRegionalUniqueNamesEnabled and BFL.AreRegionalUniqueNamesEnabled() then return name, realm end
	local character, qualifiedRealm = name:match("^([^%-]+)%-(.+)$")
	if character then return character, qualifiedRealm end
	return name, realm or (GetNormalizedRealmName and GetNormalizedRealmName())
end

local function ReadModernProfile(getProfile, name, realm)
	if not getProfile then return end
	local ok, profile = pcall(getProfile, name, realm)
	if ok and not IsSecret(profile) and type(profile) == "table" and not (issecrettable and issecrettable(profile)) then
		return profile
	end
end

local function FormatRaidProgress(killed, total)
	if not killed or not total or total < 1 or killed < 0 or killed > total or killed % 1 ~= 0 or total % 1 ~= 0 then return end
	return string.format("%.0f/%.0f", killed, total)
end

local function GetRaiderRaidLines(profile)
	local raids = ReadModernField(profile, "hasRenderableData", "boolean") == true
		and ReadModernField(profile, "raidProgress", "table")
	if not raids then return end
	local lines = {}
	for _, entry in ipairs(raids) do
		local progress = ReadModernField(entry, "current", "boolean") == true
			and ReadModernField(entry, "isMainProgress", "boolean") ~= true and ReadModernField(entry, "progress", "table")
		local raid = progress and ReadModernField(entry, "raid", "table")
		local total = ReadModernField(raid, "bossCount", "number")
		if total then
			local counts = {}
			for _, group in ipairs(progress) do
				local difficulty = ReadModernField(group, "difficulty", "number")
				local label = RAID_DIFFICULTIES[difficulty]
				local count = FormatRaidProgress(ReadModernField(group, "kills", "number"), total)
				if label and count and ReadModernField(group, "obsolete", "boolean") ~= true then
					counts[#counts + 1] = string.format("|c%s%s|r %s", RAIDER_DIFFICULTY_COLORS[difficulty], label, count)
				end
			end
			if #counts > 0 then
				local name = ReadModernField(raid, "shortNameLocale", "string") or ReadModernField(raid, "shortName", "string") or RAID
				lines[#lines + 1] = { name, table.concat(counts, "  ") }
				if #lines == 2 then break end
			end
		end
	end
	return lines
end

local function GetRaiderScoreColor(score)
	local getColor = ReadModernField(_G.RaiderIO, "GetScoreColor", "function")
	if getColor then
		local ok, r, g, b = pcall(getColor, score)
		if ok and not IsSecret(r) and not IsSecret(g) and not IsSecret(b)
			and type(r) == "number" and type(g) == "number" and type(b) == "number"
			and r >= 0 and r <= 1 and g >= 0 and g <= 1 and b >= 0 and b <= 1
		then return { r = r, g = g, b = b } end
	end
	return HIGHLIGHT_FONT_COLOR
end

local function FormatRaiderScore(score, scoreData)
	local icons = {}
	local roles = ReadModernField(scoreData, "roles", "table")
	if roles and BFL.GetRoleIconMarkup then
		for _, entry in ipairs(roles) do
			local role = ReadModernField(entry, 1, "string")
			if role then icons[#icons + 1] = BFL.GetRoleIconMarkup(role, 13) end
		end
	end
	return WithTooltipIcon(string.format("%.0f", score), table.concat(icons))
end

local function GetRaiderKeystoneLines(keystone)
	local lines = {}
	if ReadModernField(keystone, "hasRenderableData", "boolean") ~= true then return lines end
	for _, field in ipairs({ "outdated", "blocked", "softBlocked", "blockedPurged" }) do
		local value = keystone[field]
		if IsSecret(value) or value == true then return lines end
	end

	local score = ReadModernField(keystone, "currentScore", "number") or 0
	local scoreColor = score > 0 and GetRaiderScoreColor(score) or nil
	local personal = ReadModernField(keystone, "mplusCurrent", "table")
	if score > 0 then
		lines[#lines + 1] = { DUNGEON_SCORE or "Raider.IO", FormatRaiderScore(score, personal), scoreColor }
	end
	local warband = ReadModernField(keystone, "mplusWarbandCurrent", "table")
	local warbandScore = ReadModernField(warband, "score", "number")
	if warbandScore and warbandScore > math.max(0, score) then
		lines[#lines + 1] = { BFL.L.FRIEND_TOOLTIP_WARBAND_SCORE, FormatRaiderScore(warbandScore, warband),
			GetRaiderScoreColor(warbandScore) }
	end

	local level = ReadModernField(keystone, "maxDungeonLevel", "number")
	local dungeon = ReadModernField(keystone, "maxDungeon", "table")
	local dungeonName = ReadModernField(dungeon, "shortNameLocale", "string") or ReadModernField(dungeon, "shortName", "string")
	if LFG_LIST_BEST_RUN and level and level > 0 and level % 1 == 0 and dungeonName then
		local index = ReadModernField(keystone, "maxDungeonIndex", "number")
		local upgrades = ReadModernField(ReadModernField(keystone, "dungeonUpgrades", "table"), index, "number") or 0
		local prefix = ""
		if upgrades >= 1 and upgrades <= 4 and upgrades % 1 == 0 then
			prefix = "|cffffcf40" .. string.rep("+", upgrades) .. "|r"
		end
		lines[#lines + 1] = { LFG_LIST_BEST_RUN, string.format("%s|cffffffff%.0f|r %s", prefix, level, dungeonName), scoreColor }
	end
	local milestone = ReadModernField(ReadModernField(keystone, "sortedMilestones", "table"), 1, "table")
	local label = ReadModernField(milestone, "label", "string")
	local count = ReadModernField(milestone, "text", "string")
	if label and count then lines[#lines + 1] = { label, count } end
	return lines
end

local function AddModernProfileLine(tooltip, label, value, labelColor, valueColor)
	labelColor = labelColor or TOOLTIP_MUTED
	valueColor = valueColor or HIGHLIGHT_FONT_COLOR
	tooltip:AddDoubleLine(label, value, labelColor.r, labelColor.g, labelColor.b, valueColor.r, valueColor.g, valueColor.b)
end

local function AddModernRaiderProfile(tooltip, profile)
	if ReadModernField(profile, "success", "boolean") == false then return end
	local keystones = GetRaiderKeystoneLines(ReadModernField(profile, "mythicKeystoneProfile", "table"))
	local raids = GetRaiderRaidLines(ReadModernField(profile, "raidProfile", "table")) or {}
	if #keystones == 0 and #raids == 0 then return end
	AddModernSeparator(tooltip)
	AddModernText(tooltip, "Raider.IO", NORMAL_FONT_COLOR)
	for _, line in ipairs(keystones) do AddModernProfileLine(tooltip, line[1], line[2], nil, line[3]) end
	for _, line in ipairs(raids) do AddModernProfileLine(tooltip, line[1], line[2]) end
end

local function FormatArchonRanking(progress, showAverage)
	local text = FormatRaidProgress(ReadModernField(progress, "progressKilled", "number"),
		ReadModernField(progress, "progressPossible", "number"))
	if not text then return end
	local average = showAverage and ReadModernField(progress, "bestAverage", "number")
	if average and average > 0 and average <= 100 then
		local formatted = string.format("%.1f", average)
		local displayed = tonumber(formatted) or average
		for _, tier in ipairs(ARCHON_PERCENTILE_COLORS) do
			if displayed >= tier[1] then
				text = string.format("%s  |c%s%s%%|r", text, tier[2], formatted)
				break
			end
		end
	end
	return text
end

local function GetArchonSpecLabel(ranking)
	local key = ReadModernField(ranking, "spec", "string")
	if not key or key == "Unknown-Unknown" then return UNKNOWN end
	local specID = BFL.FriendTooltipProfileData.archonSpecIDs[key]
	if specID and GetSpecializationInfoByID then
		local _, name, _, icon = GetSpecializationInfoByID(specID)
		if name then
			local markup = icon and BFL.GetAtlasOrTextureMarkup and BFL.GetAtlasOrTextureMarkup(nil, icon, 13, 13)
			return WithTooltipIcon(name, markup)
		end
	end
	return key:match("^[%a]+%-([%a]+)$") or UNKNOWN
end

local function AddArchonDifficultyLine(lines, section, rankings, showAverage)
	local text = FormatArchonRanking(rankings, showAverage)
	if not text then return end
	local difficultyID = ReadModernField(section, "difficultyId", "number")
	local difficulty = ARCHON_RAID_DIFFICULTIES[difficultyID]
	local zoneName = ReadModernField(section, "zoneName", "string")
		or BFL.FriendTooltipProfileData.archonZoneNames[ReadModernField(section, "zoneId", "number")]
	local title = zoneName and (difficulty and difficulty .. " " .. zoneName or zoneName) or difficulty or RAID
	local kills = ReadModernField(section, "totalKills", "number")
	if kills and kills >= 0 and kills % 1 == 0 then
		text = text .. "  " .. BFL.L.FRIEND_TOOLTIP_ARCHON_KILLS:format(kills)
	end
	lines[#lines + 1] = { title, text, NORMAL_FONT_COLOR }
	return true
end

local function AddModernArchonProfile(tooltip, profile)
	local lines = {}
	-- A summary is the provider's progress-only view, including its parse gate.
	local summary = profile.summary
	if IsSecret(summary) then return end
	if summary ~= nil then
		AddArchonDifficultyLine(lines, summary, summary, false)
	else
		local sections = ReadModernField(profile, "sections", "table")
		if not sections then return end
		local showAverage = ReadModernField(profile, "progressOnly", "boolean") == false
		local sectionCount = 0
		for _, section in ipairs(sections) do
			local rankings = ReadModernField(section, "anySpecRankings", "table")
			if AddArchonDifficultyLine(lines, section, rankings, showAverage) then
				local specs = showAverage and ReadModernField(section, "perSpecRankings", "table")
				for _, spec in ipairs(specs or {}) do
					local text = FormatArchonRanking(spec, true)
					if text then lines[#lines + 1] = { "  " .. GetArchonSpecLabel(spec), text } end
				end
				sectionCount = sectionCount + 1
				if sectionCount == 3 then break end
			end
		end
	end
	if #lines == 0 then return end
	AddModernSeparator(tooltip)
	AddModernText(tooltip, "Warcraft Logs", ARCHON_BRAND)
	for _, line in ipairs(lines) do
		AddModernProfileLine(tooltip, line[1], line[2], line[3])
	end
end

local function AddModernExternalProfiles(tooltip, friend, account)
	if not BFL.IsMainline then return end
	local getRaiderProfile = ReadModernField(_G.RaiderIO, "GetProfile", "function")
	local getArchonProfile = not (InCombatLockdown and InCombatLockdown())
		and ReadModernField(_G.ArchonTooltip, "GetProfile", "function")
	if not getRaiderProfile and not getArchonProfile then return end
	local name, realm = GetModernProfileIdentity(friend, account)
	if not name or IsSecret(realm) or type(realm) ~= "string" or realm == "" then return end
	local raiderProfile = ReadModernProfile(getRaiderProfile, name, realm)
	if raiderProfile then AddModernRaiderProfile(tooltip, raiderProfile) end
	local archonProfile = ReadModernProfile(getArchonProfile, name, realm)
	if archonProfile then AddModernArchonProfile(tooltip, archonProfile) end
end

local function ModernClassIcon(classFile)
	if not classFile then return "" end
	local packs = BFL:GetModule("ClassIconPacks")
	local markup = packs and packs:GetMarkup(classFile, 15)
	if not markup and GetClassAtlas and BFL.GetAtlasOrTextureMarkup then
		local atlas = GetClassAtlas(classFile)
		if atlas then markup = BFL.GetAtlasOrTextureMarkup(atlas, nil, 15, 15) end
	end
	return markup or (BFL.BrokerUtils and BFL.BrokerUtils.GetClassIcon(classFile, 15)) or ""
end

local function ModernCharacterName(record, name)
	local classUtils = BFL.ClassUtils
	local classFile = classUtils and (classUtils:GetClassFileForFriend(record) or ReadModernField(record, "classFile", "string"))
	local color = classUtils and classUtils:GetClassColorByFile(classFile)
	return WithTooltipIcon(name, ModernClassIcon(classFile)), color or NORMAL_FONT_COLOR
end

local function AddModernCharacterDetails(tooltip, level, className, race, faction, area, location)
	local details = {}
	if level and level > 0 then details[#details + 1] = BFL.L.LEVEL_FORMAT:format(level) end
	if className then details[#details + 1] = className end
	if race then details[#details + 1] = race end
	if faction == "Alliance" then faction = FACTION_ALLIANCE or faction end
	if faction == "Horde" then faction = FACTION_HORDE or faction end
	if faction then details[#details + 1] = faction end
	if #details > 0 then AddModernText(tooltip, table.concat(details, " · "), TOOLTIP_MUTED) end
	if area and location and location ~= "" then area = area .. " · " .. location end
	AddModernText(tooltip, area or location)
end

local function AddModernAccount(tooltip, account, fallback, display, skipTitle, hideActivity)
	local char = ReadModernField(account, "characterName", "string")
		or ReadModernField(fallback, "characterName", "string")
	if not char and ReadModernField(fallback, "type", "string") == "wow" then
		char = ReadModernField(fallback, "name", "string")
	end
	local client = ReadModernField(account, "clientProgram", "string")
		or (ReadModernField(fallback, "type", "string") == "wow" and (BNET_CLIENT_WOW or "WoW"))
	local activity = BFL.GetTaleboundActivity and BFL.GetTaleboundActivity(account)
	if client == (BNET_CLIENT_WOW or "WoW") and char then
		if not skipTitle then
			local title, color = ModernCharacterName(account or fallback, char)
			if ReadModernField(account, "timerunningSeasonID", "number") and TimerunningUtil and TimerunningUtil.AddSmallIcon then
				title = TimerunningUtil.AddSmallIcon(title)
			end
			AddModernText(tooltip, title, color)
		end
		local location, kind, _, presenceArea
		if account and BFL.GetWoWAccountLocation then location, kind, _, presenceArea = BFL.GetWoWAccountLocation(account) end
		if kind == "ruleset" and location ~= "" then location = BFL.L.RULESET_LABEL .. " " .. location end
		if ReadModernField(account, "isInCurrentRegion", "boolean") == false and kind ~= "ruleset" then
			location = regionNames[ReadModernField(account, "regionID", "number")] or location
		end
		local area = activity or ReadModernField(account, "areaName", "string") or presenceArea
			or ReadModernField(fallback, "area", "string") or ReadModernField(fallback, "areaName", "string")
		local level = ReadModernField(account, "characterLevel", "number") or ReadModernField(fallback, "level", "number")
		local class = ReadModernField(account, "className", "string") or ReadModernField(fallback, "className", "string")
		local race = ReadModernField(account, "raceName", "string")
		race = GetSkyborneRaceLabel(account, race, kind == "ruleset") or race
		AddModernCharacterDetails(tooltip, level, class, race,
			ReadModernField(account, "factionName", "string"), area, location)
		if not area and (not location or location == "") and not hideActivity then
			AddModernText(tooltip, BFL.GetGameActivity(account))
		end
		if display and display.BuildAccountDisplay and account then
			local data = display:BuildAccountDisplay(account)
			AddModernText(tooltip, data and data.restrictionText, TOOLTIP_DANGER)
		end
	else
		local label, presence = GetGameTooltipText(client, account, hideActivity)
		local appStatus = client == "BSAp" or client == (BNET_CLIENT_APP or "App") or client == (BNET_CLIENT_CLNT or "CLNT")
		local icon = client and BFL.GetClientEmbeddedIcon and BFL:GetClientEmbeddedIcon(client, 15,
			ReadModernField(account, "subIcon", "string") or ReadModernField(account, "subIcon", "number"))
		AddModernText(tooltip, WithTooltipIcon(label, icon),
			appStatus and HIGHLIGHT_FONT_COLOR or NORMAL_FONT_COLOR)
		AddModernText(tooltip, activity or presence, TOOLTIP_MUTED)
	end
end

local function AddModernOtherAccounts(tooltip, friend, primary, display, hideActivity)
	local accounts = ReadModernField(friend, "gameAccounts", "table")
	if not accounts then return end
	local primaryID = ReadModernField(primary, "gameAccountID", "number")
	local shown, total, seen = 0, 0, {}
	for _, account in ipairs(accounts) do
		local client = ReadModernField(account, "clientProgram", "string")
		local id = ReadModernField(account, "gameAccountID", "number")
		if client and client ~= (BNET_CLIENT_APP or "App") and client ~= "CLNT" and client ~= "BSAp"
			and id and id > 0 and id ~= primaryID and not seen[id] and account ~= primary
			and BFL.CanShowGameAccount(account) then
			seen[id] = true
			total = total + 1
			if shown < 4 then
				if shown == 0 then
					AddModernSeparator(tooltip)
					AddModernText(tooltip, BFL.L.FRIEND_TOOLTIP_OTHER_ACCOUNTS, NORMAL_FONT_COLOR)
				end
				local details = display and display.GetGameAccountDetails and display:GetGameAccountDetails(friend, account) or account
				AddModernAccount(tooltip, details, nil, display, false, hideActivity)
				shown = shown + 1
			end
		end
	end
	if total > shown then AddModernText(tooltip, BFL.L.FRIEND_TOOLTIP_MORE_ACCOUNTS:format(total - shown), TOOLTIP_MUTED) end
end

local function AddModernKnownCharacters(tooltip, friend)
	local known = BFL:GetModule("KnownCharacters")
	local entries, limit, summary
	if known and known.GetTooltipEntries then entries, limit, summary = known:GetTooltipEntries(friend, tooltip) end
	if not entries then return end

	local screenHeight = UIParent and UIParent:GetHeight() or 0
	if screenHeight > 0 and tooltip.NumLines then
		-- Account for headings and wrapped text above the history, plus
		-- room for each character's wrapped name and details.
		local remainingHeight = screenHeight - 100 - tooltip:NumLines() * 23 - (summary and 72 or 0)
		limit = math.max(0, math.min(limit, math.floor(remainingHeight / (summary and 126 or 90))))
	end
	AddModernSeparator(tooltip)
	AddModernText(tooltip, BFL.L.KC_TITLE, NORMAL_FONT_COLOR)
	if summary then
		for _, line in ipairs(known:SpecTooltipLines(summary)) do AddModernText(tooltip, line, TOOLTIP_MUTED) end
	end
	for index = 1, math.min(limit, #entries) do
		local entry = entries[index]
		local title = ModernCharacterName(entry, ClassColorTextForGameAccount(entry, entry.name))
		if entry.isMain then title = BFL.L.KC_MAIN:format(title) end
		if entry.source == "manual" then title = BFL.L.KC_MANUAL:format(title) end
		if entry.lastSeen then
			local dateOK, observedDate = pcall(date, "%x", entry.lastSeen)
			if dateOK then title = BFL.L.KC_OBSERVED:format(title, observedDate) end
		end
		AddModernText(tooltip, title, TOOLTIP_MUTED)
		if entry.specText then AddModernText(tooltip, entry.specText, TOOLTIP_MUTED) end
		local area = entry.zone
		local ruleset = entry.rulesetKey and BFL.L[entry.rulesetKey]
		AddModernCharacterDetails(tooltip, entry.level, entry.className, entry.raceName, entry.factionName,
			area, ruleset and (BFL.L.RULESET_LABEL .. " " .. ruleset))
	end
	if #entries > limit then AddModernText(tooltip, BFL.L.KC_MORE:format(#entries - limit), TOOLTIP_MUTED) end
end

local MODERN_FRIEND_TOOLTIP_WIDTH = 330

function BFL:BuildModernFriendTooltip(tooltip, friend)
	if IsSecret(friend) or type(friend) ~= "table" or (issecrettable and issecrettable(friend)) then return end
	local display = self:GetModule("FriendsList")
	local isBNet = ReadModernField(friend, "type", "string") == "bnet"
	local online = ReadModernField(friend, "connected", "boolean") == true
	local private = self.StreamerMode and self.StreamerMode:IsActive()
	local hideActivity = isBNet and self.ShouldHideGameActivity(friend.friendLevel)
	local primary = ReadModernField(friend, "gameAccountInfo", "table")
	if isBNet and online and display and display.GetGameAccountDetails then
		primary = display:GetGameAccountDetails(friend, primary)
	end
	if isBNet and not BFL.CanShowGameAccount(primary) then primary = nil end
	local titleAccountName = not private and isBNet and BetterFriendlistDB and BetterFriendlistDB.showTitleFriendAccountName == true
		and self.GetTitleFriendAccountName(friend)
	local titleCharacter = not titleAccountName and online and isBNet and self.IsTitleFriend and self.IsTitleFriend(friend)
		and ReadModernField(primary, "characterName", "string")
	local title
	if private then
		title = display and display:GetDisplayName(friend) or UNKNOWN
	else
		title = isBNet and (titleAccountName or GetSafeDisplayName(friend)) or ReadModernField(friend, "name", "string")
	end
	local titleColor = isBNet and TOOLTIP_ACCOUNT or HIGHLIGHT_FONT_COLOR
	if not private and (titleCharacter or not isBNet) then
		title, titleColor = ModernCharacterName(titleCharacter and primary or friend, titleCharacter or title or UNKNOWN or "")
	end
	title = title or UNKNOWN or ""

	if isBNet and ReadModernField(friend, "isFavorite", "boolean") and self.GetAtlasOrTextureMarkup then
		local star = self.GetAtlasOrTextureMarkup(online and "friends-icon-favorites" or "friends-icon-favorites-dis", nil, 15, 15)
		tooltip:AddDoubleLine(title, star or "", titleColor.r, titleColor.g, titleColor.b, 1, 1, 1)
	else
		AddModernText(tooltip, title, titleColor)
	end
	AddModernSeparator(tooltip)

	if online then
		if primary or not isBNet then
			local character = ReadModernField(primary, "characterName", "string") or ReadModernField(friend, "characterName", "string")
			local characterInTitle = character and (titleAccountName and title == character
				or not titleAccountName and title:find(character, 1, true))
			AddModernAccount(tooltip, primary, friend, display, not isBNet or characterInTitle, hideActivity)
		else
			AddModernText(tooltip, FRIENDS_LIST_ONLINE, TOOLTIP_MUTED)
		end
		local busy = ReadModernField(friend, "isDND", "boolean") or ReadModernField(friend, "dnd", "boolean")
		local away = ReadModernField(friend, "isAFK", "boolean") or ReadModernField(friend, "afk", "boolean")
		if busy or away then AddModernText(tooltip, busy and DND or AFK, busy and TOOLTIP_DANGER or NORMAL_FONT_COLOR) end
	else
		AddModernText(tooltip, GetSafeLastOnlineText(ReadModernField(friend, "lastOnlineTime", "number")), TOOLTIP_MUTED)
	end
	AddFriendLocalTimeTooltipLine(tooltip, friend)
	if online and not private then AddModernExternalProfiles(tooltip, friend, primary) end

	local memory = self:GetModule("ContactMemory")
	local friendTags = self:GetModule("FriendTags")
	local chips = self:GetModule("TagChips")
	local embedChips = friendTags and chips and chips:CanEmbedTooltipChips(tooltip)
	local summary = memory and memory:GetTooltipSummaryForFriend(friend, not embedChips)
	local note = not private and (ReadModernField(friend, "note", "string") or ReadModernField(friend, "notes", "string"))
	local tags
	if embedChips then
		for _, tag in ipairs(friendTags:GetTagsForFriend(friend, "tooltip")) do
			if not tag.legacy then
				tags = tags or {}
				tags[#tags + 1] = tag
			end
		end
	end
	if note or summary or tags then
		AddModernSeparator(tooltip)
		AddModernText(tooltip, self.L.CONTACT_MEMORY_TOOLTIP_TITLE, NORMAL_FONT_COLOR)
		AddModernText(tooltip, note)
		if summary and summary.note ~= note then AddModernText(tooltip, summary.note) end
		if tags then
			chips:AddFriendTooltipChips(tooltip, tags, MODERN_FRIEND_TOOLTIP_WIDTH - 20)
		elseif not embedChips and summary then
			AddModernText(tooltip, summary.tagsText, TOOLTIP_ACCOUNT)
		end
	end
	local broadcast = not private and ReadModernField(friend, "customMessage", "string")
	if broadcast then
		AddModernSeparator(tooltip)
		AddModernText(tooltip, self.L.FRIEND_TOOLTIP_BROADCAST, NORMAL_FONT_COLOR)
		AddModernText(tooltip, broadcast, TOOLTIP_ACCOUNT)
		local timestamp = ReadModernField(friend, "customMessageTime", "number")
		if timestamp and timestamp > 0 and FriendsFrame_GetLastOnline and BNET_BROADCAST_SENT_TIME then
			AddModernText(tooltip, BNET_BROADCAST_SENT_TIME:format(FriendsFrame_GetLastOnline(timestamp)), TOOLTIP_MUTED)
		end
	end
	if online then AddModernOtherAccounts(tooltip, friend, primary, display, hideActivity) end
	if not private then AddModernKnownCharacters(tooltip, friend) end
	local level = ReadModernField(friend, "friendLevel", "number")
	if isBNet and self.GetBNetFriendLevelLabel and level then
		AddModernText(tooltip, self.GetBNetFriendLevelLabel(level), TOOLTIP_MUTED)
	end
end

local function ShowModernFriendTooltip(owner, friend)
	local tooltip = BFL_Tooltip
	StopFriendClock(clockTooltip)
	if FriendsTooltip then FriendsTooltip:Hide() end
	tooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if tooltip.SetMinimumWidth then
		tooltip.bflFriendTooltipPreviousWidth = tooltip.GetMinimumWidth and tooltip:GetMinimumWidth() or 0
		tooltip:SetMinimumWidth(MODERN_FRIEND_TOOLTIP_WIDTH)
	end
	BFL:BuildModernFriendTooltip(tooltip, friend)
	tooltip:Show()
end

-- Button OnEnter handler
function BFL.ShowFriendRowTooltip(self)
	if not self.friendIndex or not self.friendData then
		return
	end

	local friendData = self.friendData
	if BFL:UsesModernFriendTooltip() then
		ShowModernFriendTooltip(self, friendData)
		return
	end
	SetPrimaryGameAccountNameAsHeader(false)
	local tooltip = FriendsTooltip
	local FriendsList = BFL and BFL:GetModule("FriendsList")

	-- Determine buttonType and resolve current index
	local buttonType, resolvedIndex

	if friendData.type == "bnet" then
		buttonType = FRIENDS_BUTTON_TYPE_BNET
		if friendData._isMock then
			resolvedIndex = friendData.index
		else
			resolvedIndex = FriendsList
					and FriendsList.ResolveBNetFriendIndex
					and FriendsList:ResolveBNetFriendIndex(friendData.bnetAccountID, friendData.battleTag)
				or friendData.index
		end
	else
		buttonType = FRIENDS_BUTTON_TYPE_WOW
		if friendData._isMock then
			resolvedIndex = friendData.index
		else
			resolvedIndex = FriendsList
				and FriendsList.ResolveWoWFriendIndex
				and FriendsList:ResolveWoWFriendIndex(friendData.name)
		end
	end

	if not buttonType or not resolvedIndex or resolvedIndex <= 0 then
		return
	end

	-- Mock/Preview mode: simple GameTooltip (Blizzard's API can't resolve mock indices)
	-- NOTE: Preview Mode is internal-only (developer screenshots/testing), NOT user-facing.
	-- Do not document Preview Mode features in CHANGELOG.md.
	if friendData._isMock then
		BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
		local displayName
		if FriendsList then
			displayName = FriendsList:GetDisplayName(friendData)
		end
		displayName = displayName or friendData.name or friendData.characterName or "Unknown"
		BFL_Tooltip:SetText(displayName, 1, 1, 1)
		if friendData.characterName and friendData.level and friendData.className then
			BFL_Tooltip:AddLine(
				string.format(FRIENDS_LEVEL_TEMPLATE or "Level %d %s", friendData.level, friendData.className),
				HIGHLIGHT_FONT_COLOR.r,
				HIGHLIGHT_FONT_COLOR.g,
				HIGHLIGHT_FONT_COLOR.b
			)
		end
		if friendData.area or friendData.areaName then
			BFL_Tooltip:AddLine(
				friendData.area or friendData.areaName,
				HIGHLIGHT_FONT_COLOR.r,
				HIGHLIGHT_FONT_COLOR.g,
				HIGHLIGHT_FONT_COLOR.b
			)
		end
		if not (BFL.StreamerMode and BFL.StreamerMode:IsActive()) and friendData.note and friendData.note ~= "" then
			BFL_Tooltip:AddLine(" ")
			BFL_Tooltip:AddLine(friendData.note, 1, 0.82, 0, true)
		end

		AddContactMemoryTooltipLines(BFL_Tooltip, friendData)

		-- RaiderIO integration: query public API for M+ score in Preview Mode
		if _G.RaiderIO and _G.RaiderIO.GetProfile and friendData.characterName then
			local realm = friendData.realmName
			if (not realm or realm == "") and GetNormalizedRealmName then
				realm = GetNormalizedRealmName()
			end
			if realm and realm ~= "" then
				local profile = _G.RaiderIO.GetProfile(friendData.characterName, realm)
				if profile and profile.mythicKeystoneProfile and profile.mythicKeystoneProfile.currentScore then
					local score = profile.mythicKeystoneProfile.currentScore
					if score > 0 then
						local r, g, b = 1, 1, 1
						if _G.RaiderIO.GetScoreColor then
							r, g, b = _G.RaiderIO.GetScoreColor(score)
						end
						BFL_Tooltip:AddLine(" ")
						BFL_Tooltip:AddDoubleLine("Raider.IO M+ Score", tostring(score), 0.8, 0.8, 0.8, r, g, b)
					end
				end
			end
		end

		BFL_Tooltip:Show()
		return
	end

	-- Classic path: use FriendsFrameTooltip_Show (exists only in Classic)
	if BFL.IsClassic then
		EnsureClassicFriendsTooltipHook()

		self.buttonType = buttonType
		self.id = resolvedIndex

		tooltip.button = self
		tooltip:SetParent(UIParent)

		if FriendsFrameTooltip_Show then
			FriendsFrameTooltip_Show(self)
		end

		if not ClassicFriendsTooltipHooked then
			RefreshFriendsTooltipAdditions(tooltip, friendData)
		end

		tooltip:Show()
		return
	end

	-- Retail path: delegate to Blizzard's FriendsListButtonMixin.OnEnter()
	if FriendsListButtonMixin and FriendsListButtonMixin.OnEnter then
		proxyButton.buttonType = buttonType
		proxyButton.id = resolvedIndex
		proxyButton.friendData = friendData
		proxyButton.anchorButton = self

		-- Reparent FriendsTooltip to UIParent BEFORE Blizzard populates it.
		-- FriendsTooltip is a child of FriendsFrame in the XML, but BFL keeps
		-- FriendsFrame hidden. Without reparenting first, FriendsTooltip:Show()
		-- has a hidden parent, so external addons (ArchonTooltip, RaiderIO) that
		-- anchor GameTooltip to FriendsTooltip cannot position it correctly.
		tooltip:SetParent(UIParent)

		-- On 12.0.0+, avoid Blizzard's BNet tooltip path. It reads raw
		-- accountInfo fields through BNet_GetBNetAccountName/FriendsFrame helpers,
		-- which taints SecretValue reads when entered from addon-owned buttons.
		local usedSafeRetailBNetTooltip = false
		if (BFL.HasSecretValues or BFL.IsForever) and friendData.type == "bnet" then
			usedSafeRetailBNetTooltip = true
			ShowSafeRetailBNetTooltip(proxyButton, self, friendData)
		else
			FriendsListButtonMixin.OnEnter(proxyButton)

			-- Reposition tooltip to our actual visible button
			-- (Blizzard anchored to proxyButton which has no visible position)
			AnchorNativeFriendsTooltip(self)
		end

		ApplyStreamerModeOverride(friendData)
		if not usedSafeRetailBNetTooltip then
			if AddContactMemoryTooltipLines(tooltip, friendData) then
				ResizeFriendsTooltipForMeasuredLines(tooltip)
			end
		end
		RaiseNativeFriendsTooltipLayer()
	end
end

-- A mask change can happen without an OnLeave. Only dismiss our own hover.
function BFL:HideMaskedFriendTooltip()
	if BFL_Tooltip and BFL_Tooltip.bflFriendTooltipPreviousWidth ~= nil then
		BFL_Tooltip:Hide()
	end
	if proxyButton and FriendsTooltip and FriendsTooltip.button == proxyButton then
		FriendsTooltip.button = nil
		FriendsTooltip:Hide()
	end
end

-- Button OnLeave handler
function BFL.HideFriendRowTooltip(self)
	StopFriendClock(clockTooltip)
	BFL_Tooltip:Hide()
	SetPrimaryGameAccountNameAsHeader(false)
	local tooltip = FriendsTooltip
	-- Native tooltips reuse this frame without knowing about addon-owned lines.
	-- Hiding only the parent would show stale contact/type text on the next hover.
	HideTooltipLine(tooltip.BFLFriendLocalTimeLine)
	HideTooltipLine(tooltip.BFLFriendTypeLine)
	HideContactMemoryTooltipLines(tooltip)
	HideKnownCharacterTooltipLines(tooltip)
	tooltip.button = nil
	tooltip:Hide()
end
