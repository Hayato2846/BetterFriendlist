
local _, namespace = ...
local BFL = namespace.BFL or namespace
local L = BFL.L
local Catalog = BFL.LegacySettingsCatalog
local Review = BFL:RegisterModule("LegacySettingsReview", {})

local function IsRouteVisible(route)
	if route ~= "table" then return true end
	local ui = BFL:GetModule("FriendsUI")
	return ui and ui:IsTableActive() or false
end

local foreverText = {
	KC_AUTO = "KC_AUTO_FOREVER",
	KC_AUTO_DESC = "KC_AUTO_FOREVER_DESC",
}

local function Text(key)
	key = BFL.IsForever and foreverText[key] or key
	return L[key] or key
end

-- Lua's lower only folds ASCII on the supported WoW clients.
local upper = "ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÑÒÓÔÕÖŒÙÚÛÜÝŸАБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ"
local lower = "àáâãäåæçèéêëìíîïñòóôõöœùúûüýÿабвгдеёжзийклмнопрстуфхцчшщъыьэюя"
local folded = {}
local utf8Letter = "[\\194-\\244][\\128-\\191]+"
local nextLower = lower:gmatch(utf8Letter)
for letter in upper:gmatch(utf8Letter) do
	folded[letter] = nextLower()
end

local function Normalize(value)
	local text = (value or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
	return (text:gsub("^%s+", ""):gsub("%s+$", ""):lower():gsub(utf8Letter, folded))
end

local function OptionalText(key)
	key = BFL.IsForever and foreverText[key] or key
	return BFL_LOCALE[key] or BFL_LOCALE_ENUS[key]
end

local function Label(parent, font, value)
	local label = parent:CreateFontString(nil, "ARTWORK", font)
	label:SetText(value)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(true)
	return label
end

local function ReviewIcon(parent, name, size)
	local icon = parent:CreateTexture(nil, "ARTWORK")
	icon:SetSize(size, size)
	icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\" .. name)
	icon:SetDesaturated(true)
	return icon
end

local function TextLink(parent, text, action, compact)
	local link = CreateFrame("Button", nil, parent)
	link.BFL_DarkNoButtonChrome = true
	local normal = compact and "BetterFriendlistFontNormalSmall" or "BetterFriendlistFontNormal"
	local hover = compact and "BetterFriendlistFontHighlightSmall" or "BetterFriendlistFontHighlight"
	link.label = Label(link, normal, text)
	link.label:SetWordWrap(false)
	link:SetFontString(link.label)
	link:SetNormalFontObject(normal)
	link:SetHighlightFontObject(hover)
	link.label:ClearAllPoints()
	link.label:SetPoint("LEFT")
	link:SetHeight(24)
	link:SetScript("OnClick", action)
	return link
end

local function NavigationRow(parent, text, action, indent, compact)
	local template = OptionsListButton_OnLoad and "OptionsListButtonTemplate"
	local row = CreateFrame("Button", nil, parent, template)
	if template then
		row:RegisterForClicks("LeftButtonUp")
		row:SetScript("OnEnter", nil)
		row:SetScript("OnLeave", nil)
	end
	row.BFL_DarkNoButtonChrome = true
	row:SetHeight(32)
	row:SetScript("OnClick", action)

	row.normalFont = compact and "BetterFriendlistFontHighlightSmall" or "BetterFriendlistFontHighlight"
	row.selectedFont = compact and "BetterFriendlistFontNormalSmall" or "BetterFriendlistFontNormal"
	row.labelInset = indent or 10
	if row.Text then
		row.Text:Hide()
	end
	row.label = Label(row, row.normalFont, text)
	row.label:SetPoint("LEFT", row.labelInset, 0)
	row.label:SetPoint("RIGHT", -8, 0)
	row.label:SetHeight(28)
	row.label:SetMaxLines(2)
	row.BFL_SearchLabels = { text }

	if template then
		row:GetHighlightTexture():SetVertexColor(1, 0.82, 0.3, 0.20)
	else
		local hover = row:CreateTexture(nil, "BACKGROUND")
		hover:SetAllPoints()
		hover:SetColorTexture(1, 1, 1, 0.07)
		row:SetHighlightTexture(hover)
	end

	row.legacySelection = row:CreateTexture(nil, "BACKGROUND")
	row.legacySelection:SetAllPoints()
	row.legacySelection:SetColorTexture(1, 0.82, 0.3, 0.12)
	row.legacySelection:Hide()

	row.selection = row:CreateTexture(nil, "BACKGROUND")
	row.selection:SetPoint("TOPLEFT", 2, -2)
	row.selection:SetPoint("BOTTOMRIGHT", -2, 2)
	row.selection:Hide()

	row.marker = row:CreateTexture(nil, "ARTWORK")
	row.marker:SetPoint("TOPLEFT", 0, -4)
	row.marker:SetPoint("BOTTOMLEFT", 0, 4)
	row.marker:SetWidth(2)
	row.marker:SetColorTexture(1, 0.82, 0.3, 0.9)
	row.marker:Hide()
	return row
end

function Review:ApplyModernSettingSelection(texture, alpha)
	return BFL:GetModule("LegacySettingsStyle"):ApplyModernSettingSelection(texture, alpha)
end

local function LayoutNavigationSelection(row)
	local engine = BFL:GetModule("SkinEngine")
	if engine and engine.SkinMSUFControl then
		engine:SkinMSUFControl(row, "navigation", row.selected == true)
	end
	local modern = row.selected and Review:ApplyModernSettingSelection(row.selection)
	local legacy = row.selected and not modern
	row.selection:SetShown(modern)
	row.legacySelection:SetShown(legacy)
	row.marker:SetShown(legacy)
end

local function SelectNavigationRow(row, selected, parentSelected)
	row.selected = selected
	LayoutNavigationSelection(row)
	row.label:SetFontObject((selected or parentSelected) and row.selectedFont or row.normalFont)
	row.label:SetJustifyH("LEFT")
end

local function PositionContentRow(row, parent)
	row:ClearAllPoints()
	row:SetPoint("LEFT", parent, "LEFT", 8, 0)
	row:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
end

local function DisclosureButton(parent, action)
	local button = NavigationRow(parent, "", action, 33)
	button:SetHeight(36)
	button.BFL_SettingsSectionHeader = true
	button.label:SetFontObject("BetterFriendlistFontNormal")
	button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
	button.chevron = ReviewIcon(button, "chevron-right", 16)
	button.chevron:SetPoint("LEFT", 11, 0)
	button.chevron:SetVertexColor(0.92, 0.76, 0.45)
	return button
end

local function TopText(parent, font, text, left, top)
	local label = Label(parent, font, text)
	label:SetPoint("TOPLEFT", left, -top)
	return label
end

local function ReadPoints(frame)
	local points = {}
	for i = 1, frame:GetNumPoints() do
		points[i] = { frame:GetPoint(i) }
	end
	return points
end

local function RestorePoints(frame, points)
	frame:ClearAllPoints()
	for _, point in ipairs(points) do
		frame:SetPoint(unpack(point))
	end
end

local function GetRouteCategory(route)
	for _, category in ipairs(Catalog.categories) do
		for i = 3, #category do
			if category[i] == route then
				return category
			end
		end
	end
	return Catalog.categories[1]
end

local function BuildFriends(renderer, mixedGames, filterExamples, allTags)
	local realm = Text("SETTINGS_LEGACY_SAMPLE_REALM")
	local zone = Text("SETTINGS_LEGACY_SAMPLE_ZONE")
	local samples = BFL.LegacySettingsSocialSamples
	local aster = samples:CharacterName("SETTINGS_LEGACY_SAMPLE_ONLINE")
	local evergreen = samples:CharacterName("SETTINGS_LEGACY_SAMPLE_LONG")
	local clover = samples:CharacterName("SETTINGS_LEGACY_SAMPLE_OFFLINE")
	local classes = LOCALIZED_CLASS_NAMES_FEMALE or LOCALIZED_CLASS_NAMES_MALE or {}
	local maxLevel = BFL.GetMaxLevel and BFL.GetMaxLevel() or 60
	local playerLevel = (UnitEffectiveLevel and UnitEffectiveLevel("player")) or (UnitLevel and UnitLevel("player")) or maxLevel
	-- A non-trivial level makes the difficulty color visible even when max-level numbers are hidden.
	local sampleLevel = math.max(1, math.min(maxLevel - 1, playerLevel + 3))
	local faction = UnitFactionGroup("player") == "Horde" and "Horde" or "Alliance"
	local opposite = faction == "Horde" and "Alliance" or "Horde"
	local project = BFL.IsForever and (WOW_PROJECT_CAMELOT or 18) or WOW_PROJECT_ID
	local wow = BNET_CLIENT_WOW or "WoW"
	local gameName = BFL.GetGameName and BFL.GetGameName(wow) or WORLD_OF_WARCRAFT or "World of Warcraft"

	local function WoWAccount(id, name, classFile, classID, level, characterFaction)
		return {
			gameAccountID = id,
			isOnline = true,
			clientProgram = wow,
			characterName = name,
			className = classes[classFile] or classFile,
			classFilename = classFile,
			classID = classID,
			characterLevel = level,
			factionName = characterFaction,
			areaName = zone,
			realmName = BFL.IsForever and "PVE" or realm,
			wowProjectID = project,
			gameName = gameName,
			richPresence = zone,
			_previewTitleIcon = "Interface\\AddOns\\BetterFriendlist\\Icons\\title-icon-wow",
		}
	end

	local main = WoWAccount(1, aster, "MAGE", 8, sampleLevel, faction)
	local alt = WoWAccount(2, clover, "DRUID", 11, maxLevel, faction)
	local friends = {
		{
			type = "bnet", connected = true, battleTag = Text("SETTINGS_LEGACY_SAMPLE_ONLINE") .. "#1234", accountName = Text("SETTINGS_LEGACY_SAMPLE_ONLINE") .. " " .. Text("SETTINGS_LEGACY_SAMPLE_OFFLINE"),
			characterName = main.characterName, level = main.characterLevel, className = main.className,
			classFilename = main.classFilename, classID = main.classID, factionName = main.factionName,
			realmName = main.realmName, areaName = main.areaName, gameName = gameName,
			gameAccountInfo = main, gameAccountID = main.gameAccountID, gameAccounts = { main, alt }, numGameAccounts = 2,
			isFavorite = true, sampleNickname = clover, note = zone, canInvite = true, _isMock = true,
		},
		{
			type = "wow", connected = true, name = evergreen .. "-" .. realm, characterName = evergreen,
			level = maxLevel, className = classes.WARRIOR or "Warrior", classFilename = "WARRIOR",
			classID = 1, factionName = opposite, realmName = BFL.IsForever and "PVP" or realm,
			area = zone, wowProjectID = project, sampleTags = true, sampleTagLimit = not allTags and 3 or nil, sampleNickname = aster, note = zone,
		},
		{
			type = "bnet", connected = true, battleTag = Text("SETTINGS_LEGACY_SAMPLE_LONG") .. "#1234", accountName = evergreen,
			gameName = BFL.GetGameName and BFL.GetGameName("BSAp") or L.STATUS_MOBILE, sampleNickname = evergreen, _isMock = true,
			gameAccountInfo = {
				isOnline = true, clientProgram = "BSAp",
				_previewTitleIcon = "Interface\\AddOns\\BetterFriendlist\\Icons\\title-icon-battlenet",
			},
		},
		{
			type = "bnet", connected = false, battleTag = Text("SETTINGS_LEGACY_SAMPLE_OFFLINE") .. "#1234", accountName = clover,
			lastOnlineTime = time() - 86400, sampleNickname = clover,
		},
	}

	if mixedGames then
		local account = {
			isOnline = true, clientProgram = "WTCG", richPresence = L.ACTIVITY_PVP,
			_previewTitleIcon = "Interface\\AddOns\\BetterFriendlist\\Icons\\title-icon-hearthstone",
		}
		friends[#friends + 1] = {
			type = "bnet", connected = true, accountName = clover, battleTag = Text("SETTINGS_LEGACY_SAMPLE_ONLINE") .. "#5678",
			gameName = BFL.GetGameName and BFL.GetGameName(account.clientProgram) or L.BNET_GAME_WTCG,
			gameAccountInfo = account, gameAccounts = { account },
			_isMock = true,
		}
	end
	if filterExamples then
		friends[1].isAFK = true
		friends[2].isDND = true
	end

	local entries = {}
	for index, friend in ipairs(friends) do
		friend.uid = "bfl_settings_example_" .. index
		renderer:ApplyMobileFriendState(friend, friend.gameAccountInfo)
		entries[index] = {
			friend = friend,
			uid = friend.uid,
			isFavorite = friend.isFavorite,
			addedAge = index == 4 and 2 * 3600 or index == 2 and 8 * 86400 or nil,
		}
	end
	return entries
end

local function BuildFriendsBrokerSample(renderer)
	local friends = {}
	for _, entry in ipairs(BuildFriends(renderer, false)) do
		local friend = entry.friend
		if friend.gameAccountInfo and friend.gameAccountInfo.clientProgram == "BSAp" then break end
		friend.id = entry.uid
		friend.settingsSample = true
		if friend.gameAccountInfo then
			friend.client = friend.gameAccountInfo.clientProgram
			friend.area = friend.gameAccountInfo.areaName
		end
		friend.fullName = friend.name
		friends[#friends + 1] = friend
	end
	friends[1].isAFK = true
	return {
		friends = friends,
		groups = {
			favorites = { name = Text("GROUP_FAVORITES"), color = { r = 1, g = 0.82, b = 0 } },
			nogroup = { name = Text("GROUP_NO_GROUP"), color = { r = 0.65, g = 0.65, b = 0.65 } },
		},
		groupOrder = { "favorites", "nogroup" },
	}
end

local function GetBrokerPreviewModule(guild)
	return BFL:GetModule(guild and "GuildBroker" or "Broker")
end

local function SampleWindowTitle(scene, titleContainer)
	local title = Label(titleContainer or scene, "BetterFriendlistFontHighlightSmall", "")
	title:SetWordWrap(false)
	title:SetJustifyH("CENTER")
	title:SetPoint("TOPLEFT", scene, "TOPLEFT", 8, -1)
	title:SetPoint("TOPRIGHT", scene, "TOPRIGHT", -8, -1)
	title:SetHeight(22)
	return title
end

function Review:RenderBrokerSample(width)
	local guild = self.sample == "guildBroker"
	local broker = GetBrokerPreviewModule(guild)
	if not broker then return end
	local titleContainer = self.previewShell.TitleContainer
	local scene = self.brokerSample
	if not scene then
		scene = CreateFrame("Frame", nil, self.preview)
		scene:SetAllPoints(self.preview)
		scene.display = SampleWindowTitle(scene, titleContainer)
		scene.summary = Label(scene, "BetterFriendlistFontHighlightSmall", "")
		scene.summary:SetJustifyH("CENTER")
		scene.surface = CreateFrame("Frame", nil, scene)
		scene.surface:SetPoint("TOP", scene, "TOP", 0, -29)
		scene.surface:SetSize(width, 1)
		scene.summary:SetPoint("TOP", scene.surface, "BOTTOM", 0, -4)
		self.brokerSample = scene
	end
	scene:Show()
	self.previewTitle:Hide()
	self.previewRule:SetShown(not titleContainer)
	if titleContainer then titleContainer:Show() end
	scene.display:Show()

	local sample
	if guild then
		self.guildBrokerSampleData = self.guildBrokerSampleData or BFL.LegacySettingsSocialSamples:BuildGuildBrokerSample()
		sample = self.guildBrokerSampleData
	else
		sample = BuildFriendsBrokerSample(self.sampleContext)
	end
	sample.tooltip = scene.tooltip
	local tt, label, icon, summary = broker:RenderSettingsSample(scene.surface, sample)
	scene.tooltip = tt
	if not tt then
		return
	end

	scene.display:SetText((icon and ("|T" .. icon .. ":16:16|t  ") or "") .. label)
	scene.summary:SetWidth(width)
	scene.summary:SetText(summary or "")
	scene.summary:SetShown(summary ~= nil)
	local previewHeight = math.min(270, self.sampleHeightLimit)
	local summaryHeight = summary and (scene.summary:GetStringHeight() + 4) or 0
	local tooltipWidth, tooltipHeight = tt:GetWidth(), tt:GetHeight()
	local maxTooltipHeight = math.max(1, previewHeight - 29 - 7 - summaryHeight)
	local scale = math.min(1, width / math.max(1, tooltipWidth), maxTooltipHeight / math.max(1, tooltipHeight))
	tt:SetScale(scale)
	scene.surface:SetSize(tooltipWidth * scale, tooltipHeight * scale)
	self.preview:SetHeight(previewHeight)
end

local sampleGroups = {
	{ id = "favorites", label = "GROUP_FAVORITES", count = 1, total = 1 },
	{ id = "ingame", label = "GROUP_INGAME", count = 1, total = 1, onlineOnly = true, collapsed = true },
	{ id = "recentlyadded", label = "GROUP_RECENTLY_ADDED", count = 1, total = 1 },
	{ id = "nogroup", label = "GROUP_NO_GROUP", count = 0, total = 0 },
}

local function BuildGroups(db, friends, automatic, targetID, renderer)
	local Groups = BFL:GetModule("Groups")
	local colors = db:Get("groupColors") or {}
	local countColors = db:Get("groupCountColors") or {}
	local arrowColors = db:Get("groupArrowColors") or {}
	local backgrounds = db:Get("groupHeaderBackgrounds") or {}
	local hideEmpty = db:Get("hideEmptyGroups", false)
	local order = {}
	for index, id in ipairs(db:Get("groupOrder") or {}) do
		order[id] = index
	end
	local enabled = {
		favorites = db:Get("showFavoritesGroup", true),
		ingame = db:Get("enableInGameGroup", false),
		recentlyadded = db:Get("enableRecentlyAddedGroup", false),
		nogroup = true,
	}
	local groupNames = db:Get("builtinGroupOverrides") or {}
	local registry = automatic and BFL:GetModule("FilterSortRegistry")
	local filter = db:Get("quickFilter", "all")
	local tertiary = db:Get("enableTertiarySort", false) and db:Get("tertiarySort", "none")
	local sortPlan = registry and registry:CreateSortPlan(db:Get("primarySort", "status"),
		db:Get("secondarySort", "name"), false, tertiary)
	local recent = automatic and BFL:GetModule("RecentlyAdded")
	local duration = recent and recent:GetDurationSeconds(db) or 0
	local mode = db:Get("inGameGroupMode", "same_game")
	local accordion = automatic and db:Get("accordionGroups", false)
	local data = {}
	local hiddenEmpty = {}

	local function GetMembers(id, smartPlan)
		local members, total, online, visibleOnline = {}, 0, 0, 0
		for _, entry in ipairs(friends) do
			local friend = entry.friend
			local matches = (smartPlan and BFL:GetModule("FilterSortRegistry"):EvaluateSmartGroup(smartPlan, friend))
				or id == "bfl_settings_group"
				or (id == "favorites" and friend.isFavorite)
				or (id == "ingame" and renderer:IsFriendInGameForGroup(friend, mode))
				or (id == "recentlyadded" and recent and entry.addedAge and recent:IsWithinDuration(entry.addedAge, duration))
			if matches then
				total = total + 1
				if friend.connected then
					online = online + 1
				end
				if not registry or registry:EvaluateQuickFilter(filter, friend) then
					members[#members + 1] = entry
					if friend.connected then
						visibleOnline = visibleOnline + 1
					end
				end
			end
		end
		if sortPlan then
			table.sort(members, function(a, b)
				return registry:CompareFriendsWithSortPlan(a.friend, b.friend, sortPlan)
			end)
		end
		return members, total, online, visibleOnline
	end
	local function Add(group, index)
		local id = group.id
		local style = Groups and Groups:GetHeaderStyle(id)
		local configuredName = groupNames[id] and groupNames[id].name
		local color = colors[id] or (style and style.color) or (Groups and Groups:GetBuiltinDefaultColor(id))
		local total = group.total
		local online = group.online or group.count
		local count = group.count
		local members
		local collapsed = group.collapsed == true or (accordion and #data > 0)
		if group.smartPlan then
			members, total, online = GetMembers(id, group.smartPlan)
			count = #members
		elseif automatic then
			local visibleOnline
			members, total, online, visibleOnline = GetMembers(id)
			count = #members
			if hideEmpty and visibleOnline == 0 then
				hiddenEmpty[#hiddenEmpty + 1] = configuredName or group.name or Text(group.label)
				return
			elseif count == 0 and filter ~= "all" then
				return
			end
		elseif count > 0 then
			members = { friends[group.friendIndex or 1] }
		end
		collapsed = collapsed or count == 0
		data[#data + 1] = {
			groupId = id,
			name = configuredName or group.name or Text(group.label),
			count = count,
			onlineCount = online,
			totalCount = total,
			onlineOnly = group.onlineOnly or (style and style.onlineOnly),
			collapsed = collapsed,
			order = order[id] or (1000 + index),
			virtualTagGroup = group.virtualTagGroup, tagProfile = group.tagProfile,
			smartIcon = group.smartIcon, smartFilterId = group.smartFilterId,
			sampleColors = {
				color = color,
				backgroundColor = backgrounds[id],
				countColor = countColors[id] or (style and style.countColor) or color,
				arrowColor = arrowColors[id] or (style and style.arrowColor) or color,
			},
			exampleFriends = not collapsed and members or nil,
		}
	end
	if automatic then
		Add({ id = "bfl_settings_group", label = "SETTINGS_LEGACY_SAMPLE_ZONE", count = 1, total = 1 }, 0)
	end
	local shownTarget = false
	for index, group in ipairs(sampleGroups) do
		local id = group.id
		if id == targetID or (automatic and enabled[id]) or (not automatic and (id ~= "recentlyadded" or enabled[id])) then
			if not automatic and group.total == 0 and hideEmpty and id ~= targetID then
				hiddenEmpty[#hiddenEmpty + 1] = groupNames[id] and groupNames[id].name or group.name or Text(group.label)
			else
				Add(group, index)
				shownTarget = shownTarget or id == targetID
			end
		end
	end
	if targetID and not shownTarget then
		local target = Groups and Groups:Get(targetID)
		if not target and Groups and (targetID:match("^tag:") or targetID:match("^smart:")) then target = Groups:GetDisplayGroups()[targetID] end
		if target then
			Add({ id = targetID, name = target.name, count = 1, total = 1, friendIndex = 2,
				smartIcon = target.virtualSmartGroup and target.icon, smartFilterId = target.smartFilterId, smartPlan = target.smartPlan,
				virtualTagGroup = target.virtualTagGroup, tagProfile = target.tagProfile }, 5)
		end
	end
	if #data == 0 and not automatic then
		-- Keep a representative non-empty header when all automatic groups are off.
		Add({ id = "bfl_settings_group", label = "SETTINGS_LEGACY_SAMPLE_ZONE", count = 1, total = 1, friendIndex = 2 }, 6)
	end
	table.sort(data, function(a, b) return a.order < b.order end)
	return data, #hiddenEmpty > 0 and table.concat(hiddenEmpty, ", ") or nil
end

function Review:PreviewGroup(groupId)
	if self.active and self.sample == "groups" then
		self.sampleGroupID = groupId
		if self.sampleViewport then self.sampleViewport:SetVerticalScroll(0) end
		self:QueueSample()
	end
end

function Review:RenderHeaderSample(width, sampleDB, sampleTop, sampleStreamer)
	local friendsUI = BFL:GetModule("FriendsUI")
	local modern = friendsUI and friendsUI:IsModernActive()
	if sampleDB and sampleDB:Get("sampleInterfaceStyle") then
		modern = sampleDB:Get("sampleInterfaceStyle") == "modern"
	end
	local db = sampleDB or BFL:GetModule("DB")
	local simple = db:Get("simpleMode", false)
	local buttonShown = db:Get("showStreamerModeButton", true)
	local streamer = BFL:GetModule("StreamerMode")
	local streamerActive = sampleStreamer
	if streamerActive == nil then
		streamerActive = self.sampleContext.settingsSampleStreamerMode or streamer:IsActive() == true
	end
	local scene = self.headerSample
	if not scene then
		scene = CreateFrame("Frame", nil, sampleDB and self or self.preview)
		scene.title = Label(scene, "BetterFriendlistFontNormal", "BetterFriendlist")
		scene.title:SetWordWrap(false)
		scene.tag = CreateFrame("Frame", nil, scene, "BFLBattleNetTagVisualTemplate")
		scene.tag.Tag:SetWordWrap(false)
		scene.tag.Tag:SetMaxLines(1)
		scene.streamer = CreateFrame("Button", nil, scene, "BFLStreamerModeButtonVisualTemplate")
		scene.streamer:EnableMouse(false)
		scene.searchRow = CreateFrame("Frame", nil, scene)
		scene.search = CreateFrame("EditBox", nil, scene.searchRow, "SearchBoxTemplate")
		scene.search:SetAutoFocus(false)
		scene.search:EnableMouse(false)
		scene.legacyPortrait = scene:CreateTexture(nil, "ARTWORK")
		scene.legacyPortrait:SetSize(42, 42)
		scene.legacyPortrait:SetPoint("TOPLEFT", 0, 0)
		if SetPortraitToTexture then
			SetPortraitToTexture(scene.legacyPortrait, "Interface\\AddOns\\BetterFriendlist\\Textures\\PortraitIcon")
		end
		self.headerSample = scene
	end
	scene:ClearAllPoints()
	scene:SetPoint("TOPLEFT", sampleTop and 0 or 8, -(sampleTop or 35))
	if modern and not scene.native then
		local native = CreateFrame("Frame", nil, scene, "ButtonFrameTemplate")
		native.BFL_DarkManagedSubtree = true
		native:SetPoint("TOPLEFT")
		native:SetPoint("TOPRIGHT")
		if native.Inset then native.Inset:Hide() end
		if native.CloseButton then native.CloseButton:SetScript("OnClick", nil) end
		native:EnableMouse(false)
		local title = native.TitleContainer and native.TitleContainer.TitleText or native.TitleText
		if title then title:SetText("BetterFriendlist") end

		local surface = CreateFrame("Frame", nil, native, "BFLModernFriendsSurfaceTemplate")
		surface:SetAllPoints(native)
		local mask = surface:CreateMaskTexture()
		mask:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetPoint("TOPLEFT", native, "TOPLEFT", 4, 0)
		mask:SetPoint("BOTTOMRIGHT", native, "BOTTOMRIGHT", -4, 4)
		surface.TopFade:AddMaskTexture(mask)
		surface.BottomFade:AddMaskTexture(mask)
		scene.topSurface = surface

		local bar = CreateFrame("Frame", nil, surface, "BFLModernBattleNetBarSurfaceTemplate")
		local background = native.Bg or native
		bar:SetPoint("TOPLEFT", background, "TOPLEFT", -3, -1)
		bar:SetPoint("TOPRIGHT", background, "TOPRIGHT", 3, -1)
		bar.MenuButton:EnableMouse(false)
		bar.CopyBattleTagButton:EnableMouse(false)
		scene.native = native
		scene.battleNet = bar
		scene.PortraitOverlay = CreateFrame("Frame", nil, native, "BFLModernPortraitVisualTemplate")
		scene.PortraitOverlay:SetFrameLevel(bar:GetFrameLevel() + 1)

		scene.StatusDropdown = CreateFrame("DropdownButton", nil, bar, "WowStyle1DropdownTemplate")
		scene.StatusDropdown:EnableMouse(false)
		if scene.StatusDropdown.Arrow then scene.StatusDropdown.Arrow:EnableMouse(false) end
		-- Keep the status icon separate from the dropdown artwork replaced by the skin.
		local statusOverlay = CreateFrame("Frame", nil, scene.StatusDropdown)
		statusOverlay:SetAllPoints()
		local statusIcon = statusOverlay:CreateTexture(nil, "OVERLAY")
		BFL.SetTextureOrAtlas(statusIcon, "friends-status-busy", "Interface\\FriendsFrame\\StatusIcon-DnD")
		statusIcon:SetSize(19, 19)
		statusIcon:SetPoint("CENTER", scene.StatusDropdown, "LEFT", 19, 0)
		scene.statusIcon = statusIcon

		scene.sort = CreateFrame("DropdownButton", nil, scene.searchRow, "WowStyle1FilterDropdownTemplate")
		scene.sort.resizeToText = false
		scene.sort:SetSize(92, 29)
		scene.sort:SetPoint("RIGHT", -7, 0)
		scene.sort:EnableMouse(false)
		BFL.SetDropdownText(scene.sort, SORT or (SORT_BY or L.RAID_TOOLS_SORT_HEADER):gsub(":%s*$", ""))
		scene.filter = CreateFrame("DropdownButton", nil, scene.searchRow, "WowStyle1FilterDropdownTemplate")
		scene.filter.resizeToText = false
		scene.filter:SetSize(92, 29)
		scene.filter:SetPoint("RIGHT", scene.sort, "LEFT", -7, 0)
		scene.filter:EnableMouse(false)
		BFL.SetDropdownText(scene.filter, FILTER or "")
	end

	scene:SetWidth(width)
	scene.title:ClearAllPoints()
	scene.title:SetPoint("TOPLEFT", simple and 4 or 50, -3)
	scene.title:SetPoint("TOPRIGHT", -29, -3)
	scene.title:SetShown(not modern)
	scene.legacyPortrait:SetShown(not modern and not simple)
	if scene.native then scene.native:SetShown(modern == true) end

	local tag = scene.tag
	local toggle = scene.streamer
	local streamerText = db:Get("streamerModeHeaderText", L.STREAMER_MODE_TITLE)
	local sampleTag = L.SETTINGS_LEGACY_SAMPLE_ONLINE .. "#1234"
	if modern then
		local native, bar = scene.native, scene.battleNet
		tag:SetParent(bar)
		scene.BattlenetFrame = tag
		local palette, themed = friendsUI:GetModernThemeColors()
		tag.Tag:SetText(BFL.FrameInitializer:FormatBattleTagDisplay(sampleTag, themed, streamerActive, streamerText))
		tag.Tag:SetWidth(math.min(tag.Tag:GetUnboundedStringWidth() + 1, math.max(1, width - 210)))
		friendsUI:ApplyModernPortrait(native, scene, simple)
		friendsUI:LayoutBattleTagActions(bar, scene, toggle)
		friendsUI:ApplyBattleNetHeaderTheme(bar, tag, scene.StatusDropdown, palette, themed)
		friendsUI:ApplyModernContactSurfaceTheme(scene.topSurface, palette, themed)
		local engine = themed and not palette.externalShell and BFL:GetModule("SkinEngine")
		local dark = engine and engine:IsActive() and BFL:GetModule("DarkTheme")
		if dark then
			if not (native.BFL_DarkBackdrop and native.BFL_DarkBackdrop:IsShown()) then
				dark:SkinModernFrameShell(engine, native)
			end
			engine:StyleBackdrop(native, palette.background, palette.border)
		end
		-- The theme hooks the close button for hover feedback. Keep the sample inert.
		if native.CloseButton then native.CloseButton:EnableMouse(false) end
		tag.Tag:SetTextColor(unpack(themed and (palette.battleTagText or palette.text) or { 0.345, 0.667, 0.867 }))
	else
		tag:SetParent(scene)
		tag:ClearAllPoints()
		tag:SetWidth(math.min(width - 12, BFL.IsClassic and 160 or 190))
		tag.Tag:SetWidth(math.max(1, tag:GetWidth() - 12))
		tag:SetPoint("TOP", scene, "TOP", 0, -25)
		tag.Tag:SetText(streamerActive and streamerText or sampleTag)
		tag.Tag:SetTextColor(0.345, 0.667, 0.867)
		tag.Background:Show()
		toggle:SetParent(scene)
		toggle:ClearAllPoints()
		toggle:SetSize(24, 24)
		toggle:SetPoint("TOPRIGHT", -4, 2)
	end
	tag:SetShown(modern or not simple)
	toggle:SetShown(buttonShown)
	streamer:ApplyToggleButtonVisualState(toggle, streamerActive)

	local showSearch = not simple or db:Get("simpleModeShowSearch", true)
	scene.searchRow:SetShown(showSearch)
	if scene.filter then
		scene.filter:SetShown(modern and not simple)
		scene.sort:SetShown(modern and not simple)
	end
	if modern then
		scene.searchRow:SetParent(scene.topSurface)
		scene.searchRow:SetHeight(50)
		friendsUI:ConstrainModernDropdownText(scene.filter, 1)
		friendsUI:ConstrainModernDropdownText(scene.sort, 1)
		friendsUI:LayoutModernContactTopSurface(scene.topSurface, scene.native, scene.battleNet, scene.searchRow)
		friendsUI:LayoutModernContactBottomFade(scene.topSurface, scene.native)
		friendsUI:LayoutModernContactSearch(scene.search, scene.searchRow, scene.filter, simple)
		-- The Battle.net strip starts 22 pixels below the title. The search row
		-- overlaps the bottom 5 pixels, where the native content fade begins.
		scene:SetHeight(22 + scene.battleNet:GetHeight() + (showSearch and scene.searchRow:GetHeight() - 5 or 0))
	else
		local y = simple and 23 or 57
		scene.searchRow:SetParent(scene)
		scene.searchRow:ClearAllPoints()
		scene.searchRow:SetPoint("TOPLEFT", 0, -y)
		scene.searchRow:SetPoint("TOPRIGHT", 0, -y)
		scene.searchRow:SetHeight(28)
		scene.search:ClearAllPoints()
		scene.search:SetPoint("LEFT", 8, 0)
		scene.search:SetPoint("RIGHT", -4, 0)
		scene.search:SetHeight(simple and 22 or 28)
		if scene.search.Instructions then scene.search.Instructions:SetText(SEARCH or "") end
		scene:SetHeight(y + (showSearch and scene.searchRow:GetHeight() or 0))
	end
	if sampleDB and scene.native then scene.native:SetHeight(scene:GetHeight()) end
	scene:Show()
	return scene:GetHeight() + 5, modern and scene.native or nil
end

local function PrepareFilterSamples(data)
	local tags = BFL:GetModule("FriendTags")
	local searchable = tags and tags:CanDisplayTags("search")
	for index, item in ipairs(data) do
		local friend = item.friend
		friend.settingsSample = true
		friend.index = index
		friend.sampleGroupIDs = { friend.isFavorite and "favorites" or "nogroup" }
		friend.sampleRecentlyAdded = index == 2 and 1 or nil
		if index == 2 then
			-- Use only group definitions. A sample never inherits real memberships.
			local db = BFL:GetModule("DB")
			friend.sampleGroupIDs = { "ingame", "recentlyadded" }
			friend.canInvite = true
			for id in pairs(db:Get("customGroups", {})) do
				friend.sampleGroupIDs[#friend.sampleGroupIDs + 1] = id
			end
		elseif not friend.connected then
			friend.lastOnlineTime = time() - 100 * 86400
		end
		friend.sampleTagIDs = searchable and {} or nil
		if friend.sampleTags and searchable then
			local labels, sources = {}, {}
			for _, tag in ipairs(tags:GetAllTagDefinitions()) do
				if tags:ShouldIncludeTagOnSurface(tag, "search") then
					labels[#labels + 1] = tag.name
					local chip = tags:GetChipLabel(tag)
					if chip and chip ~= "" and chip ~= tag.name then labels[#labels + 1] = chip end
					friend.sampleTagIDs[#friend.sampleTagIDs + 1] = tag.id
					if tag.source then sources[tag.source] = true end
				end
			end
			friend.sampleTagText = table.concat(labels, " ")
			friend.sampleTagCount = #friend.sampleTagIDs
			friend.sampleTagSource = sources.blizzard and (sources.custom and "blizzard custom" or "blizzard")
				or (sources.custom and "custom" or "")
		end
	end
end

local function ShowFilterSampleChoices(review, matches, total)
	if matches == nil then
		if review.filterMatches then
			review.filterMatches:Hide()
			review.filterExcluded:Hide()
		end
		review.filterShowExcluded = nil
		return
	end
	if not review.filterMatches then
		local function Select(excluded)
			review.filterShowExcluded = excluded
			review.sampleIndex = 1
			if review.sampleViewport then review.sampleViewport:SetVerticalScroll(0) end
			review:QueueSample()
		end
		local matchesRow = NavigationRow(review.preview, "", function() Select(false) end, 6, true)
		matchesRow:SetPoint("TOPLEFT", 8, -51)
		matchesRow:SetPoint("TOPRIGHT", review.preview, "TOP", -2, -51)
		local excludedRow = NavigationRow(review.preview, "", function() Select(true) end, 6, true)
		excludedRow:SetPoint("TOPLEFT", review.preview, "TOP", 2, -51)
		excludedRow:SetPoint("TOPRIGHT", -8, -51)
		matchesRow:SetHeight(26)
		excludedRow:SetHeight(26)
		review.filterMatches, review.filterExcluded = matchesRow, excludedRow
	end
	review.filterMatches.label:SetText(L.QF_MATCHES .. " (" .. matches .. ")")
	review.filterExcluded.label:SetText(L.QF_EXCLUDED .. " (" .. (total - matches) .. ")")
	SelectNavigationRow(review.filterMatches, not review.filterShowExcluded)
	SelectNavigationRow(review.filterExcluded, review.filterShowExcluded == true)
	review.filterMatches:Show()
	review.filterExcluded:Show()
end

-- Explain one failed branch of the selected sample, using the same evaluator
-- as the draft. A negated group can fail even when every child passes.
local function ExcludedSampleRule(settings, registry, node, friend)
	if node.type == "condition" then return settings:GetQuickFilterRuleLabel(node) end
	if node.negate then
		local group = node.op == "OR" and L.QF_ANY or L.QF_ALL
		return L.QF_NOT .. " (" .. group .. ")"
	end
	for _, child in ipairs(node.children or {}) do
		if not registry:EvaluateSettingsFilterAST(child, friend) then
			return ExcludedSampleRule(settings, registry, child, friend)
		end
	end
end

function Review:ApplyFilterSample(data, db)
	local Registry = BFL:GetModule("FilterSortRegistry")
	local tab = self.content.FilterSortTab
	local sorting = tab and tab.bflBuilderKind == "sorter"
	local primary = db:Get("primarySort", Registry.FALLBACK_PRIMARY_SORT)
	local secondary = db:Get("secondarySort", Registry.FALLBACK_SECONDARY_SORT)
	local filter = Registry.FALLBACK_FILTER
	if not Registry:AreBuilderFeaturesEnabled() then
		ShowFilterSampleChoices(self)
		if self.filterSampleLabel then self.filterSampleLabel:Hide() end
		return {}
	end
	local draft = not sorting and self.route == "filters" and self.settings:GetQuickFilterDraft()
	local private = draft and BFL.StreamerMode and BFL.StreamerMode:IsActive()
	local label
	if sorting then
		primary = tab.bflSelectedSorterId or primary
		label = Registry:GetSorterText(primary)
	elseif draft then
		label = L.QF_DRAFT
		if not private and draft.name and draft.name ~= "" then label = label .. " · " .. draft.name end
	else
		filter = tab and tab.bflSelectedFilterId or filter
		label = Registry:GetQuickFilterText(filter)
	end

	local title = self.filterSampleLabel
	if not title then
		title = TopText(self.preview, "BetterFriendlistFontNormalSmall", "", 8, 35)
		title:SetPoint("TOPRIGHT", -8, -35)
		title:SetMaxLines(1)
		self.filterSampleLabel = title
	end
	title:SetText(label)
	title:Show()
	if not draft or draft.invalid or not draft.ast then
		ShowFilterSampleChoices(self)
		if draft then return {}, draft.invalid or L.SETTINGS_LEGACY_NO_RESULTS end
	end

	PrepareFilterSamples(data)
	local results, matches = {}, 0
	local excluded = self.filterShowExcluded == true
	for _, item in ipairs(data) do
		local included
		if draft then
			-- A hidden or unsaved draft has no usable live quick-filter selection.
			included = Registry:EvaluateSettingsFilterAST(draft.ast, item.friend)
		else
			included = sorting or Registry:EvaluateQuickFilter(filter, item.friend)
		end
		if included then matches = matches + 1 end
		if (not included) == excluded then results[#results + 1] = item end
	end
	local tertiary = db:Get("enableTertiarySort", false) and db:Get("tertiarySort", "none")
	local plan = Registry:CreateSortPlan(primary, secondary, sorting, tertiary)
	table.sort(results, function(a, b) return Registry:CompareFriendsWithSortPlan(a.friend, b.friend, plan) end)

	if sorting then return results end
	if draft then
		ShowFilterSampleChoices(self, matches, #data)
		local current = excluded and results[math.min(self.sampleIndex, #results)]
		if current and not private then
			local rule = ExcludedSampleRule(self.settings, Registry, draft.ast, current.friend)
			if rule then return results, L.QF_UNMET .. " · " .. rule end
		end
	end
	return results, string.format(L.QF_SAMPLES_COUNT, #results, #data)
end

function Review:ReleaseSample()
	if self.toastTests then self.toastTests:Hide() end
	self.toastVariant = nil
	if self.sampleTimer then
		self.sampleTimer:Cancel()
		self.sampleTimer = nil
	end
	for _, widget in pairs(self.sampleWidgets) do
		widget:Hide()
		widget:ClearAllPoints()
		widget.elementData = nil
		widget.friendData = nil
	end
	if self.favoriteHighlight then self.favoriteHighlight:Hide() end
	if self.sampleContext then
		wipe(self.sampleContext.displayNameCache)
		self.sampleContext.settingsSampleStreamerMode = nil
	end
	if self.brokerSample then
		BFL.BrokerUtils.ReleaseSettingsTooltip(self.brokerSample.tooltip)
		self.brokerSample.tooltip = nil
		self.brokerSample.display:Hide()
		self.brokerSample:Hide()
	end
	if self.toastTitle then self.toastTitle:Hide() end
	if self.brokerSample or self.toastTitle then
		self.previewTitle:Show()
		self.previewRule:Show()
		if self.previewShell.TitleContainer then self.previewShell.TitleContainer:Hide() end
	end
	self.guildBrokerSampleData = nil
	BFL.LegacySettingsSocialSamples:Hide(self.preview)
	if self.headerSample then self.headerSample:Hide() end
	if self.preview.tableSampleHeader then self.preview.tableSampleHeader:Hide() end
	if self.filterSampleLabel then self.filterSampleLabel:Hide() end
	ShowFilterSampleChoices(self)
	if self.sampleViewport then
		self.sampleViewport:SetVerticalScroll(0)
		self.sampleViewport:Hide()
	end
	self.preview:Hide()
	self.previewShell:Show()
end

function Review:GetSampleViewport()
	if not self.sampleViewport then
		local viewport = self.settings:CreateSettingsScrollFrame(self.preview)
		local rows = CreateFrame("Frame", nil, viewport)
		viewport:SetScrollChild(rows)
		self.sampleViewport = viewport
		self.sampleRows = rows
	end
	return self.sampleViewport, self.sampleRows
end

local function GetTableSampleView(data)
	local ui = BFL:GetModule("FriendsUI")
	if not (ui and ui:IsTableActive()) then return end
	for _, entry in ipairs(data) do
		if entry.friend or (entry.exampleFriends and #entry.exampleFriends > 0) then return BFL:LoadTableView() end
	end
end

local function SampleVariant(entry)
	local guide = entry and entry[4]
	return guide and guide.sampleVariant
end

-- The sample itself stays inert. These actions are siblings of the sample
-- so they remain clickable after theme changes and preview refreshes.
local function ToastTestBar(review, width, maxHeight, inline)
	local notifications = BFL:GetModule("Notifications")
	local parent = inline and review.frame.MainInset or review.preview
	local bar = review.toastTests
	if not bar then
		bar = CreateFrame("Frame", nil, parent)
		bar.buttons, bar.activeButtons = {}, {}
		review.toastTests = bar
	elseif bar:GetParent() ~= parent then
		review.toastVariant = nil
		bar:SetParent(parent)
	end
	local buttons, active = bar.buttons, bar.activeButtons
	local function Action(index, label, variant)
		local button = buttons[index]
		if not button then
			button = BFL.SettingsComponents:CreateButton(bar, label, function()
				if variant == "quickJoin" then notifications:PreviewQuickJoin()
				else notifications:Preview(variant == "online") end
			end, L.NOTIF_PREVIEW)
			button:HookScript("OnEnter", function()
				if review.helpTooltips then return end
				review.toastVariant = variant
				review:QueueSample()
			end)
			button:HookScript("OnLeave", function()
				if review.toastVariant == variant then
					review.toastVariant = nil
					review:QueueSample()
				end
			end)
			buttons[index] = button
		end
		button:SetText(label)
		button:Show()
		return math.max(94, math.ceil(button:GetFontString():GetStringWidth()) + 26)
	end
	local buttonWidth
	if BFL.IsMainline and review.settings.editingQuickJoinLines then
		buttonWidth = Action(3, L.NOTIF_TEST_QUICK_JOIN, "quickJoin")
		if buttons[1] then
			buttons[1]:Hide()
			buttons[2]:Hide()
		end
		active[1], active[2] = buttons[3], nil
	else
		buttonWidth = math.max(Action(1, L.NOTIF_TEST_ON, "online"), Action(2, L.NOTIF_TEST_OFF, "offline"))
		if buttons[3] then buttons[3]:Hide() end
		active[1], active[2] = buttons[1], buttons[2]
	end
	local span = #active * (buttonWidth + 8) - 8
	local height = 24
	local scale = math.min(1, width / span, maxHeight / (height + 44))
	bar:SetScale(scale)
	bar:SetSize(span, height)
	bar:ClearAllPoints()
	if inline then
		bar:SetPoint("BOTTOM", review.scroll, "TOP", 0, 7 / scale)
	else
		bar:SetPoint("BOTTOM", review.preview, "BOTTOM", 0, 7)
	end
	for i, button in ipairs(active) do
		button:ClearAllPoints()
		button:SetSize(buttonWidth, height)
		button:SetPoint("TOPLEFT", (i - 1) * (buttonWidth + 8), 0)
	end
	local style = BFL:GetModule("LegacySettingsStyle")
	if style then style:SkinActions(active) end
	bar:Show()
	return math.ceil(height * scale) + 7
end

function Review:RenderSample()
	local FriendsList = BFL:GetModule("FriendsList")
	local db = BFL:GetModule("DB")
	if not (self.sample and FriendsList and db and self.preview:IsShown()) then
		return
	end
	if self.preview.tableSampleHeader then self.preview.tableSampleHeader:Hide() end
	local width = math.max(1, self.preview:GetWidth() - 16)
	if self.sample == "broker" or self.sample == "guildBroker" then
		self.previewNote:Hide()
		self.sampleNext:Hide()
		if self.sample == "broker" then
			self.sampleContext = self.sampleContext or FriendsList:CreateSettingsSampleContext(self.preview)
			if not self.sampleContext then return end
			self.sampleContext:UpdateSettingsCache()
		end
		self:RenderBrokerSample(width)
		return
	end
	local maxSocialHeight = math.max(self.sample == "notifications" and 1 or 50, self.sampleHeightLimit - 42)
	local actionsHeight = self.sample == "notifications" and ToastTestBar(self, width, maxSocialHeight) or 0
	local variant = self.toastVariant or SampleVariant(self.guideEntry)
	if self.sample == "notifications" then
		if BFL.IsMainline and self.settings.editingQuickJoinLines then variant = "quickJoin" end
		-- The native title bar can cover text drawn on the preview itself.
		local title, container = self.previewTitle, self.previewShell.TitleContainer
		if container then
			self.toastTitle = self.toastTitle or SampleWindowTitle(self.preview, container)
			title = self.toastTitle
			self.previewTitle:Hide()
			self.previewRule:Hide()
			container:Show()
			title:Show()
		end
		local event = variant == "quickJoin" and "TAB_QUICK_JOIN" or variant == "offline" and "OFFLINE_STATUS" or "ONLINE_STATUS"
		title:SetText(Text("FRIEND_TAGS_EDITOR_PREVIEW") .. " · " .. Text(event))
	elseif self.previewTitle then
		self.previewTitle:SetText(Text(self.route == "stream" and "STREAMER_MODE_SAMPLE" or "SETTINGS_LEGACY_SAMPLE"))
	end
	local socialHeight = BFL.LegacySettingsSocialSamples:Show(self.sample, self.preview, width, db,
		math.max(1, maxSocialHeight - actionsHeight), self.singleSample, nil, variant)
	if socialHeight then
		self.sampleNext:Hide()
		self.previewNote:Hide()
		self.preview:SetHeight(socialHeight + actionsHeight)
		return
	end
	self.sampleContext = self.sampleContext or FriendsList:CreateSettingsSampleContext(self.preview)
	if not self.sampleContext then return end
	self.sampleContext.settingsSampleStreamerMode = self.route == "stream" and true or nil
	self.sampleContext:UpdateSettingsCache()
	local previewFilters = self.sample == "filters"
	local smartPreview = self.sample == "groups" and self.sampleGroupID and self.sampleGroupID:match("^smart:")
	local data = BuildFriends(self.sampleContext, self.route == "automatic" or previewFilters or smartPreview,
		previewFilters or smartPreview, self.route == "tags")
	if smartPreview then PrepareFilterSamples(data) end
	local hiddenEmpty
	local filterNote
	if self.sample == "groups" then
		data, hiddenEmpty = BuildGroups(db, data, self.route == "automatic", self.sampleGroupID, self.sampleContext)
	end
	local y = 35
	if self.sample == "filters" then
		data, filterNote = self:ApplyFilterSample(data, db)
		y = y + (self.filterMatches and self.filterMatches:IsShown() and 46 or 19)
	end
	local nativeFrame, frameInset
	if self.route == "layout" or self.route == "stream" then
		local headerHeight
		headerHeight, nativeFrame = self:RenderHeaderSample(width)
		y = y + headerHeight
		frameInset = nativeFrame and 8
		if frameInset then width = math.max(1, width - frameInset * 2) end
	end
	self.previewShell:SetShown(not nativeFrame)
	if self.route == "rowFonts" then
		local friendsUI = BFL:GetModule("FriendsUI")
		if not friendsUI or not friendsUI:IsModernActive() then
			y = y + BFL.LegacySettingsSocialSamples:ShowLegacyTabFonts(self.preview, width, y)
		elseif self.preview.legacyTabFonts then
			self.preview.legacyTabFonts:Hide()
		end
	end
	local tableView = GetTableSampleView(data)
	local showSelf = self.route == "rows" and db:Get("showSelfInFriendsList", false)
	local selfGuide = showSelf and self.guideEntry and self.guideEntry[4] and self.guideEntry[4].selfExample
	if showSelf then
		table.insert(data, 1, { selfExample = true })
	end
	local note = filterNote
	if hiddenEmpty then
		note = L.SETTINGS_LEGACY_SAMPLE_EMPTY_HIDDEN:format(hiddenEmpty)
	elseif #data == 0 and not filterNote then
		note = L.SETTINGS_LEGACY_NO_RESULTS
	elseif self.route == "rows" and not tableView then
		local format, disabled, isDefault = db:GetInfoFormatString()
		if disabled or (not isDefault and not (format and format:lower():find("%level%", 1, true))) then
			note = L.SETTINGS_LEGACY_SAMPLE_LEVEL_HINT
		end
	end
	self.previewNote:SetMaxLines(previewFilters and 2 or 0)
	self.previewNote:SetText(note or "")
	self.previewNote:SetWidth(width)
	self.previewNote:SetShown(note ~= nil)
	local noteHeight = note and (self.previewNote:GetStringHeight() + 6) or 0
	local headerY = y
	if tableView then y = y + 26 end
	local heightLimit = math.max(42, self.sampleHeightLimit - y - noteHeight - 7 - (frameInset or 0))
	local entryHeights, totalHeight = {}, 0
	for index, entry in ipairs(data) do
		local height = self.sampleContext:GetSettingsSampleRowHeight(index, entry, width)
		for _, example in ipairs(entry.exampleFriends or {}) do
			height = height + self.sampleContext:GetSettingsSampleRowHeight(index, example, width)
		end
		entryHeights[index] = height
		totalHeight = totalHeight + height
	end

	local single = self.singleSample or (previewFilters and self.filterShowExcluded)
		or (not self.sampleDocked and totalHeight > heightLimit)
	local selection = math.max(1, math.min(self.sampleIndex, #data))
	if single and self.sampleGroupID then
		for index, entry in ipairs(data) do
			if entry.groupId == self.sampleGroupID then
				selection = index
				break
			end
		end
	end
	local first = single and selection or 1
	if single and self.route == "rows" and (self.favoriteHovered or selfGuide) then first = 1 end
	local last = single and math.min(first, #data) or #data
	local sceneHeight = single and (entryHeights[first] or 0) or totalHeight
	local rowWidth = sceneHeight > heightLimit and math.max(1, width - 20) or width
	self.sampleNext:SetShown(single and #data > 1)
	self.sampleNext.label:SetText(string.format("%d / %d  ›", first, #data))

	local viewport, rows = self:GetSampleViewport()
	local viewportParent = nativeFrame and self.headerSample.topSurface or self.preview
	if tableView then
		local header = tableView:RenderSettingsSampleHeader(self.preview, rowWidth)
		if header:GetParent() ~= viewportParent then header:SetParent(viewportParent) end
		header:ClearAllPoints()
		header:SetPoint("TOPLEFT", self.preview, "TOPLEFT", 8 + (frameInset or 0), -headerY)
	end
	if viewport:GetParent() ~= viewportParent then
		viewport:SetParent(viewportParent)
		if viewport.ScrollBar then viewport.ScrollBar:SetParent(viewportParent) end
	end
	local rowY, indexUsed = 0, 0
	local function PlaceSampleRow(entry)
		indexUsed = indexUsed + 1
		local widget = self.sampleContext:RenderSettingsSample(rows, self.sampleWidgets, indexUsed, entry, rowWidth)
		widget:ClearAllPoints()
		widget:SetPoint("TOPLEFT", 0, -rowY)
		widget.BFL_SettingsSampleData = entry
		widget:Show()
		rowY = rowY + widget:GetHeight()
	end
	for index = first, last do
		local entry = data[index]
		PlaceSampleRow(entry)
		for _, example in ipairs(entry.exampleFriends or {}) do PlaceSampleRow(example) end
	end
	for index = indexUsed + 1, #self.sampleWidgets do
		self.sampleWidgets[index]:Hide()
	end
	local viewportHeight = math.min(rowY, heightLimit)
	viewport:ClearAllPoints()
	viewport:SetPoint("TOPLEFT", self.preview, "TOPLEFT", 8 + (frameInset or 0), -y)
	viewport:SetSize(rowWidth, math.max(1, viewportHeight))
	viewport.BFL_SettingsContentHeight = rowY
	rows:SetSize(rowWidth, math.max(1, rowY))
	viewport:SetShown(indexUsed > 0)
	viewport:UpdateScrollChildRect()
	viewport:SetVerticalScroll(math.min(viewport:GetVerticalScroll(), viewport:GetVerticalScrollRange()))
	self.settings:UpdateLegacySettingsScrollbar(viewport)
	y = y + viewportHeight
	if nativeFrame then
		y = y + frameInset
		nativeFrame:SetHeight(y - 35)
	end
	self.previewNote:ClearAllPoints()
	self.previewNote:SetPoint("TOPLEFT", 8, -y - 3)
	self.previewNote:SetPoint("TOPRIGHT", -8, -y - 3)
	self.preview:SetHeight(y + noteHeight + 7)
	if single then
		self.sampleIndex = selection
		self.sampleCount = #data
	end
end

local function DisableSampleMouse(frame, viewport)
	if not frame or frame == viewport or (viewport and frame == viewport.ScrollBar) or not frame:IsShown() then
		return
	end
	frame:EnableMouse(false)
	for _, child in ipairs({ frame:GetChildren() }) do
		DisableSampleMouse(child, viewport)
	end
end

function Review:KeepSamplesPassive()
	local viewport = self.sampleViewport
	DisableSampleMouse(self.headerSample, viewport)
	if viewport and viewport:IsShown() then DisableSampleMouse(self.sampleRows) end
	DisableSampleMouse(self.preview.legacyTabFonts)
	DisableSampleMouse((self.preview.socialSamples or {})[self.sample])
	for _, lane in ipairs(self.comparisonLanes or {}) do DisableSampleMouse(lane) end
end

function Review:QueueSample()
	if not self.active then return end
	if not (self.sample and self.preview:IsVisible()) then
		if self.guideEntry then self:QueueComparison() end
		return
	end
	if self.sampleTimer then return end
	self.sampleTimer = C_Timer.NewTimer(0, function()
		self.sampleTimer = nil
		local dock = BFL:GetModule("SettingsPreviewDock")
		if dock and dock.resizing then dock.previewDirty = true; return end
		self:RenderSample()
		local style = BFL:GetModule("LegacySettingsStyle")
		if style then style:SkinPreview(self) end
		-- Skins can install mouse handlers on native widgets. Keep the examples
		-- inert after styling while preserving the sample picker and scrollbar.
		self:KeepSamplesPassive()
		self:LayoutSettingHelp()
		if dock then dock:RefreshSkinLevels() end
		self:RefreshHeight()
	end)
end

function Review:RefreshHeight()
	if not self.active or not self.frame:IsShown() then
		return
	end
	local height
	if self.pageFrame:IsShown() then
		if self.home and self.home:IsShown() then
			local top, notesTop = self.pageFrame:GetTop(), self.home.notes:GetTop()
			height = (top and notesTop and top - notesTop or 0) + self.home.notes:GetHeight() + 12
		else
			height = self.listHeight or 0
		end
	elseif self.route then
		height = self.controlsHeight or 0
	end
	if height then
		self.scroll.BFL_SettingsContentHeight = height
		self.content:SetHeight(math.max(height, self.scroll:GetHeight()))
		self.scroll:UpdateScrollChildRect()
		self.settings:UpdateLegacySettingsScrollbar(self.scroll)
	end
end

-- Keep the split stable as the pointer moves between short and long help texts.
local function DockWidth(review, width)
	if not review.sample and Catalog.HasTextOnlyHelp(review.route) then
		return math.max(268, math.min(300, math.floor(width * 0.30)))
	end
	return math.min(432, width - 484)
end

function Review:Layout()
	if not self.active then
		return
	end
	local inset = self.frame.MainInset
	local width = inset:GetWidth()
	if width < 100 then
		return
	end
	local top = -42
	self:LayoutSupport(width)
	local navHeight = math.min(33, math.max(26, (self.sidebar:GetHeight() - 8) / #self.visibleNavRows))
	for index, row in ipairs(self.visibleNavRows) do
		local y = 2 - (index - 1) * navHeight
		row:SetPoint("TOPLEFT", 0, y)
		row:SetPoint("TOPRIGHT", 0, y)
		row:SetHeight(navHeight)
		row.label:ClearAllPoints()
		row.label:SetPoint("LEFT", row.labelInset, 0)
		row.label:SetWidth(math.max(1, self.sidebar:GetWidth() - row.labelInset - 8 - (row.BFL_NewBadgeWidth or 0)))
		if row.selected then
			LayoutNavigationSelection(row)
		end
	end
	local hasGuides = self.guideRows and #self.guideRows > 0
	local hasSideContent = self.sample or hasGuides
	local detached = hasSideContent and width < 815
	local host, expanded = BFL:GetModule("SettingsPreviewDock"):Update(self, detached)
	local beside = hasSideContent and not detached
	local dockWidth = beside and DockWidth(self, width) or 0
	local tooltips = detached and not expanded and hasGuides
	if self.helpTooltips ~= tooltips then
		self:HideSettingTooltip()
		if tooltips then
			self.pinnedGuideID, self.pinPress = nil, nil
			self.markComparison = false
			if self.hoverTint then self.hoverTint:Hide() end
		end
	end
	self.previewDetached, self.helpTooltips = detached, tooltips
	-- A closed or space-limited dock has no visible preview to host these actions.
	if self.sample == "notifications" and tooltips then
		top = top - ToastTestBar(self, width - 33, math.max(1, inset:GetHeight() + top - 41), true)
	elseif self.toastTests and self.toastTests:GetParent() == inset then
		self.toastTests:Hide()
	end
	self.scroll:ClearAllPoints()
	self.scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", beside and -(dockWidth + 38) or -25, 41)
	self.scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, top)
	self:LayoutPreview()
	if self.home and self.home:IsShown() then
		self.home:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, top)
		self.home:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -25, top)
		self.scroll:SetPoint("TOPLEFT", self.home.rule, "BOTTOMLEFT", -12, -4)
	end
	self.content:SetWidth(math.max(1, width - (beside and (dockWidth + 46) or 33)))
	self:FitPageLabels()
	if self.home and self.home:IsShown() then
		self:LayoutHome()
	end
	self:RefreshHeight()
end


-- A detached resize must not relayout navigation or the editable settings.
-- During the drag, native anchors and clipping track the new viewport; sample
-- rendering and comparison skinning run once the resize has finished.
function Review:LayoutPreview(sizing)
	local inset, top = self.frame.MainInset, -42
	local hasGuides = self.guideRows and #self.guideRows > 0
	local hasSideContent = self.sample or hasGuides
	local detached, tooltips = self.previewDetached, self.helpTooltips
	local dock = BFL:GetModule("SettingsPreviewDock")
	local host = detached and dock.window.content
	local dockWidth = not detached and DockWidth(self, inset:GetWidth()) or 0
	self.sampleDocked = hasSideContent
	self.helpVisible = hasGuides and not tooltips
	self.sampleHeightLimit = detached and math.max(80, host:GetHeight() - (hasGuides and 220 or 0) - 8)
		or math.max(100, inset:GetHeight() + top - 46 - (hasGuides and 224 or 0))
	self.singleSample = self.sample and self.sampleHeightLimit < 190
	if self.sample and not tooltips then
		self.preview:ClearAllPoints()
		self.preview:SetPoint("TOPRIGHT", host or inset, "TOPRIGHT", detached and 0 or -12, detached and 0 or top)
		self.preview:SetWidth(detached and host:GetWidth() or dockWidth)
		self.preview:Show()
		if not sizing then self:QueueSample() end
	else
		self.preview:Hide()
	end
	if self.helpVisible then
		local help = self.hoverHelp
		help:ClearAllPoints()
		if detached then
			if self.sample then help:SetPoint("TOPLEFT", self.preview, "BOTTOMLEFT", 0, -8)
			else help:SetPoint("TOPLEFT", host, "TOPLEFT") end
			help:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT")
		elseif self.sample then
			help:SetPoint("TOPRIGHT", self.preview, "BOTTOMRIGHT", 0, -8)
		else
			help:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -12, top)
		end
		if not detached then help:SetWidth(dockWidth) end
	end
	if not sizing then self:LayoutSettingHelp() end
end

local function HideTabFrames(content)
	for _, tabName in ipairs(Catalog.tabs) do
		if content[tabName] then
			content[tabName]:Hide()
		end
	end
end

function Review:ResetScroll()
	self.scroll:UpdateScrollChildRect()
	self.scroll:SetVerticalScroll(0)
end

function Review:ClearFocus()
	self.focusedRow = nil
	self.highlight:Hide()
	self.highlight:ClearAllPoints()
	self.focused = nil
	if self.focusTimer then
		self.focusTimer:Cancel()
		self.focusTimer = nil
	end
end

function Review:Focus(frame, settingRow, settingKey)
	if not frame then
		return
	end
	self:ClearFocus()
	self.focused = frame
	self.focusTimer = C_Timer.NewTimer(0, function()
		self.focusTimer = nil
		if not (self.active and frame:IsVisible()) then
			return
		end
		self:RefreshHeight()
		self.scroll:UpdateScrollChildRect()
		local target = settingRow or frame
		local top, targetTop, targetBottom = self.content:GetTop(), target:GetTop(), target:GetBottom()
		if top and targetTop and targetBottom then
			local offset = self.scroll:GetVerticalScroll()
			local height = self.scroll:GetHeight()
			local first, last = top - targetTop, top - targetBottom
			local margin = 12
			if settingRow then
				local context = math.min(110, height * 0.25)
				offset = math.min(first - margin, math.max(first - context, last - height + margin))
			elseif first < offset + margin then
				offset = first - margin
			elseif last > offset + height - margin then
				offset = math.min(first - margin, last - height + margin)
			end
			local range = self.scroll:GetVerticalScrollRange()
			if settingRow and self.scroll.BFL_SettingsContentHeight then
				range = math.min(range, math.max(0, self.scroll.BFL_SettingsContentHeight - height))
			end
			self.scroll:SetVerticalScroll(math.min(range, math.max(0, offset)))
		end
		local highlight = self.highlight
		if settingRow then
			if not self:ApplyModernSettingSelection(highlight) then
				highlight:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
				highlight:SetTexCoord(0, 1, 0, 1)
				highlight:SetVertexColor(0.510, 0.773, 1, 0.65)
				highlight:SetBlendMode("ADD")
			end
			highlight:SetPoint("TOPLEFT", settingRow, "TOPLEFT", -8, 3)
			highlight:SetPoint("BOTTOMRIGHT", settingRow, "BOTTOMRIGHT", 8, -3)
		else
			highlight:SetBlendMode("BLEND")
			highlight:SetVertexColor(1, 1, 1, 1)
			highlight:SetColorTexture(1, 0.8, 0.25, 0.9)
			highlight:SetWidth(2)
			highlight:SetPoint("TOPLEFT", frame, "TOPLEFT", -4, 0)
			highlight:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -4, 0)
		end
		highlight:Show()
		self.focusedRow = settingRow
		if settingRow then
			local slot
			for index, entry in pairs(settingRow.BFL_SettingGuide or {}) do
				if entry[3] == settingKey then slot = index; break end
			end
			self:ShowSettingHelp(settingRow, slot)
		end
	end)
end

local function FindLabel(row, label, depth)
	for _, value in pairs(row.BFL_SearchLabels or {}) do
		if Normalize(value) == label then
			return row
		end
	end
	if row.GetText and Normalize(row:GetText()) == label then
		return row
	end
	if row.nameText and Normalize(row.nameText:GetText()) == label then
		return row
	end
	if depth < 2 and row.GetChildren then
		for _, child in ipairs({ row:GetChildren() }) do
			local match = child:IsShown() and FindLabel(child, label, depth + 1)
			if match then
				return match
			end
		end
	end
	return false
end

local function FindVisibleControl(review, key, section)
	local label = Normalize(Text(key))
	for _, row in ipairs(review.controlRows or {}) do
		if row:IsVisible() and review.controlSections[row] == section then
			local match = FindLabel(row, label, 0)
			if match then return match, row end
		end
	end
end

local function Stack(frames, parent)
	local height = 6
	for index, frame in ipairs(frames) do
		-- Change only the vertical anchor. Controls retain their own width and insets.
		local points = ReadPoints(frame)
		frame:ClearAllPoints()
		for _, point in ipairs(points) do
			if point[1] ~= "TOP" then
				frame:SetPoint(unpack(point))
			end
		end
		local previous = frames[index - 1]
		local gap = previous and frame.BFL_SettingsSectionHeader and 12 or 4
		height = height + frame:GetHeight() + gap
		if previous then
			frame:SetPoint("TOP", previous, "BOTTOM", 0, -gap)
		else
			frame:SetPoint("TOP", parent, "TOP", 0, -6)
		end
	end
	return height + 8
end

-- Stack anchors follow height changes. Measure after the preview has taken its
-- share of the window, including when a resize moves it into a separate panel.
function Review:FitPageLabels()
	local rows = self.stackedRows
	if not rows then return end
	local height = 14
	for index, row in ipairs(rows) do
		local width = row:GetWidth()
		if width > 1 then
			if row.BFL_WrappingNotice then
				-- GetWidth can still reflect the unwrapped intrinsic width here.
				local available = math.max(1, self.content:GetWidth() - row.BFL_WrappingNotice)
				row:SetWidth(available)
				row:SetHeight(0)
				local lines = math.max(1, math.ceil(row:GetUnboundedStringWidth() / available))
				row:SetHeight(math.max(16 * lines, row:GetStringHeight() + 4))
			elseif row.BFL_WrappingCheckbox then
				local label = row.BFL_WrappingCheckbox
				label:SetWidth(math.max(1, width - (row.BFL_NewTrailingSpace or 0) - 46))
				row:SetHeight(math.max(24, label:GetStringHeight() + 6))
			elseif row.BFL_SettingGridLabels and row.LeftCheckbox and row.RightCheckbox then
				local layout = row:GetScript("OnSizeChanged")
				if layout then layout(row, width, row:GetHeight()) end
			end
		end
		height = height + row:GetHeight() + (index > 1 and row.BFL_SettingsSectionHeader and 12 or 4)
	end
	self.controlsHeight = height
end

local friendRowSections = {
	{ id = "identity", title = "SETTINGS_LEGACY_ROWS_IDENTITY" },
	{ id = "names", section = "SETTINGS_NAME_FORMAT_HEADER" },
	{ id = "info", section = "SETTINGS_INFO_FORMAT_HEADER" },
	{ id = "details" },
	{ id = "status", title = "SETTINGS_LEGACY_ROWS_STATUS" },
	{ id = "favorites", title = "SETTINGS_LEGACY_ROWS_FAVORITES" },
}

function Review:ArrangeFriendControls(tab, rows)
	local grouped = { identity = {}, names = {}, info = {}, details = {}, status = {}, favorites = {} }
	for _, row in ipairs(rows) do
		local section = self.controlSections[row]
		local key = row.BFL_FriendRowSection
			or (section == "SETTINGS_NAME_FORMAT_HEADER" and "names")
			or (section == "SETTINGS_INFO_FORMAT_HEADER" and "info")
		if key and (row.BFL_SettingsSectionHeader or row.BFL_SearchLabels or row.BFL_WrappingNotice or row:GetHeight() > 12) then
			table.insert(grouped[key], row)
		else
			row:Hide()
		end
	end

	self.friendSectionRows = self.friendSectionRows or {}
	local ordered = {}
	for _, section in ipairs(friendRowSections) do
		local controls = grouped[section.id]
		if #controls > 0 then
			if section.title then
				local header = self.friendSectionRows[section.id]
				if not header then
					header = BFL.SettingsComponents:CreateHeader(tab, Text(section.title), section.title)
					self.friendSectionRows[section.id] = header
				end
				header:Show()
				self.sectionRows[section.title] = header
				ordered[#ordered + 1] = header
			end
			for _, row in ipairs(controls) do
				ordered[#ordered + 1] = row
			end
		end
	end
	self.sectionRows.SETTINGS_DISPLAY_OPTIONS = self.friendSectionRows.identity
	return ordered
end

-- Keep the existing search and help IDs while presenting all five controls
-- for a given line together. The same mapping opens a collapsed search hit.
local function ToastGroup(section, key)
	local line = key and key:match("^NOTIF_%u+([123])$")
	if line then return "NOTIF_LINE" .. line end
	if section == "NOTIF_FRAME" or section == "NOTIF_COLORS" then return section end
end

-- Summaries use the same per-tab settings as the controls. Keep the whole
-- format available on hover even when the column truncates a long string.
local function ToastLiteral(value)
	return (value:gsub("|", "||"):gsub("%c", " "))
end

function Review:RefreshToastLines()
	local quickJoin = self.settings.editingQuickJoinLines
	local notifications = BFL:GetModule("Notifications")
	for index = 1, 3 do
		local header = self.toastHeaders["NOTIF_LINE" .. index]
		local height = 30
		if header.summary:IsShown() then
			local format = notifications:GetToastLineFormat(index, quickJoin)
			if format == "" then
				format = L.NOTIF_OFF
			elseif format:lower() == "%default%" and header.defaultFormat then
				format = format .. "  (" .. header.defaultFormat() .. ")"
			end
			local size = notifications:StyleToastLineSummary(header.summary, index, quickJoin)
			header.summary:SetText(ToastLiteral(format))
			height = math.max(height, math.ceil(size * 1.15) + 8)
		end
		header:SetHeight(height)
	end
end

local toastColorFields = { "border", "background", "online", "offline" }
local toastColorLabels = { "NOTIF_BORDER_COLOR", "NOTIF_BG_COLOR", "NOTIF_ON_COLOR", "NOTIF_OFF_COLOR" }

function Review:RefreshToastColors()
	local header = self.toastHeaders.NOTIF_COLORS
	local quickJoin = self.settings.editingQuickJoinLines
	local colors = BFL:GetModule("DB"):Get(header.prefix .. "Colors") or {}
	local count = quickJoin and 3 or 4
	local custom = false
	for index = 1, count do
		if colors[toastColorFields[index]] then custom = true break end
	end
	header.summary:SetText(custom and L.SETTINGS_THEME_CUSTOM or L.SETTINGS_THEME_HEADER)
	header.summary:SetPoint("RIGHT", -10 - count * 21, 0)
	local notifications = BFL:GetModule("Notifications")
	-- Use the same slot order and resolved colors as the open pickers.
	for index, key in ipairs(toastColorFields) do
		local chip = header.chips[index]
		local visible = index <= count and header.summary:IsShown()
		chip:SetShown(visible)
		chip.edge:SetShown(visible)
		if visible then
			local r, g, b, image = notifications:GetToastSwatch(key, quickJoin)
			chip:SetPoint("CENTER", header, "RIGHT", -18 - (count - index) * 21, 0)
			if image then chip:SetTexture(image)
			else chip:SetColorTexture(r, g, b, 1) end
		end
	end
	for _, row in ipairs(self.controlRows) do
		if row.RefreshAutomaticColor and row:IsShown() then row:RefreshAutomaticColor() end
	end
end

local function HideToastSummary(header)
	if BFL_Tooltip and BFL_Tooltip:GetOwner() == header then BFL_Tooltip:Hide() end
end

local function ShowToastSummary(header)
	if not header.summary:IsShown() then return end
	local tip = BFL_Tooltip
	tip:SetOwner(header, "ANCHOR_RIGHT")
	tip:SetText(header.label:GetText())
	if header.chips then
		local colors = BFL:GetModule("DB"):Get(header.prefix .. "Colors") or {}
		local quickJoin = header.prefix == "toastQuickJoin"
		local notifications = BFL:GetModule("Notifications")
		for i = 1, quickJoin and 3 or 4 do
			local key = quickJoin and i == 3 and "NOTIF_QUICK_JOIN_COLOR" or toastColorLabels[i]
			local field = toastColorFields[i]
			local r, g, b, image = notifications:GetToastSwatch(field, quickJoin)
			local value = string.format("#%02X%02X%02X", math.floor(r * 255 + 0.5),
				math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
			if image then
				local media = BFL:GetModule("DB"):Get(header.prefix .. "Background")
				value = media and media:match("^lsm:(.+)") and ToastLiteral(media:sub(5)) or L.SETTINGS_THEME_HEADER
			elseif not colors[field] then
				value = L.SETTINGS_THEME_HEADER .. "  " .. value
			end
			tip:AddDoubleLine(Text(key), value, 1, 0.82, 0, 1, 1, 1)
		end
	else
		tip:AddLine(header.summary:GetText(), 1, 1, 1, true)
		if header.prefix then
			local db = BFL:GetModule("DB")
			for _, row in ipairs(header.frameRows) do
				if row.BFL_ToastMediaLabel then
					tip:AddDoubleLine(row.BFL_SettingGuide[1][1], ToastLiteral(row.BFL_ToastMediaLabel()), 1, 0.82, 0, 1, 1, 1)
				end
			end
			tip:AddDoubleLine(L.NOTIF_OPACITY, db:Get(header.prefix .. "Opacity") .. "%", 1, 0.82, 0, 1, 1, 1)
			tip:AddDoubleLine(L.BROKER_SETTINGS_SHOW_ICON, db:Get(header.prefix .. "ShowIcon") and YES or NO, 1, 0.82, 0, 1, 1, 1)
		end
	end
	tip:Show()
end

local function ToastHeader(tab, key, action)
	local header = DisclosureButton(tab, action)
	header:SetHeight(30)
	PositionContentRow(header, tab)
	header.label:ClearAllPoints()
	header.label:SetPoint("LEFT", header.labelInset, 0)
	header.label:SetWordWrap(false)
	header.summary = Label(header, "BetterFriendlistFontHighlight", "")
	header.summary:SetWordWrap(false)
	header.summary:SetJustifyH("RIGHT")
	header.summary:SetPoint("LEFT", header.label, "RIGHT", 12, 0)
	header.summary:SetPoint("RIGHT", -10, 0)
	if key == "NOTIF_COLORS" then
		header.chips = {}
		for i = 1, 4 do
			local chip = header:CreateTexture(nil, "OVERLAY")
			chip:SetSize(13, 13)
			chip.edge = header:CreateTexture(nil, "ARTWORK")
			chip.edge:SetPoint("CENTER", chip)
			chip.edge:SetSize(15, 15)
			chip.edge:SetColorTexture(0.5, 0.5, 0.5, 0.7)
			header.chips[i] = chip
		end
	end
	header:SetScript("OnEnter", ShowToastSummary)
	header:SetScript("OnLeave", HideToastSummary)
	header:SetScript("OnHide", HideToastSummary)
	return header
end

function Review:ToggleToastGroup(tab, key)
	HideToastSummary(self.toastHeaders[key])
	local expanded = not self.toastExpanded[key]
	self.toastExpanded[key] = expanded
	self:ClearFocus()
	-- Reuse the current controls and help bindings, including pending edits.
	local ordered, groups = self:ArrangeToastControls(tab, self.controlRows)
	self:LayoutControls(tab, ordered)
	if expanded then
		-- Reveal as much of the newly opened group as fits, keeping its heading in view.
		local rows = groups[key]
		local first, last = self.sectionRows[key]:GetTop(), rows[#rows]:GetBottom()
		local top, bottom = self.scroll:GetTop(), self.scroll:GetBottom()
		if first and last and top and bottom then
			local delta = math.min(top - first - 8, bottom - last + 8)
			if delta > 0 then
				self.scroll:SetVerticalScroll(math.min(self.scroll:GetVerticalScrollRange(), self.scroll:GetVerticalScroll() + delta))
			end
		end
	end
end

function Review:ArrangeToastControls(tab, rows)
	local ordered, text = {}, {}
	local groups = { NOTIF_FRAME = {}, NOTIF_COLORS = {}, NOTIF_LINE1 = {}, NOTIF_LINE2 = {}, NOTIF_LINE3 = {} }
	for _, row in ipairs(rows) do
		local section = self.controlSections[row]
		if section == "NOTIF_TITLE" or section == "NOTIF_SOUNDS" then
			ordered[#ordered + 1] = row
		elseif row.BFL_SettingsSectionHeader then
			if section == "NOTIF_TEXT" then text[#text + 1] = row else row:Hide() end
		elseif row.BFL_SettingGuide then
			local key = ToastGroup(section, row.BFL_SettingGuide[1][3])
			local target = groups[key] or text
			target[#target + 1] = row
			if key then
				local show = self.toastExpanded[key] and row.BFL_LegacyAvailable
				if not show and row.Input and row.Input:HasFocus() then row.Input:ClearFocus() end
				row:SetShown(show == true)
			end
		else
			row:Hide()
		end
	end

	self.toastHeaders = self.toastHeaders or {}
	local function AddGroup(key)
		local header = self.toastHeaders[key]
		if not header then
			header = ToastHeader(tab, key, function() self:ToggleToastGroup(tab, key) end)
			self.toastHeaders[key] = header
		end
		header.label:SetText(Text(key))
		header.summary:SetShown(not self.toastExpanded[key])
		header.chevron:SetRotation(self.toastExpanded[key] and -math.pi / 2 or 0)
		header:Show()
		self.sectionRows[key] = header
		ordered[#ordered + 1] = header
		for _, row in ipairs(groups[key]) do ordered[#ordered + 1] = row end
	end
	AddGroup("NOTIF_FRAME")
	AddGroup("NOTIF_COLORS")
	-- Font shadow applies to all three lines.
	self.sectionRows.NOTIF_FONTS = self.sectionRows.NOTIF_TEXT
	for _, row in ipairs(text) do ordered[#ordered + 1] = row end
	for index = 1, 3 do AddGroup("NOTIF_LINE" .. index) end
	local quickJoin = self.settings.editingQuickJoinLines
	local prefix = quickJoin and "toastQuickJoin" or "toast"
	local db = BFL:GetModule("DB")
	local frame, colors = self.toastHeaders.NOTIF_FRAME, self.toastHeaders.NOTIF_COLORS
	frame.prefix, colors.prefix, frame.frameRows = prefix, prefix, groups.NOTIF_FRAME
	local style = db:Get(prefix .. "Style") == "blizzard" and L.SETTINGS_THEME_BLIZZARD or "BetterFriendlist"
	frame.summary:SetText(string.format("%s  ·  %d × %d  ·  %d%%", style, db:Get(prefix .. "Width") or 340,
		db:Get(prefix .. "Height") or 80, db:Get(prefix .. "Scale") or 100))
	self:RefreshToastColors()
	for index = 1, 3 do
		local key = "NOTIF_LINE" .. index
		local first = groups[key][1]
		self.toastHeaders[key].defaultFormat = first and first.BFL_ToastDefault
	end
	self:RefreshToastLines()
	return ordered, groups
end

local function IsFavoriteGuide(entries)
	for _, entry in ipairs(entries or {}) do
		if entry[3] == "SETTINGS_ENABLE_FAVORITE_ICON" or entry[3] == "SETTINGS_FAVORITE_ICON_STYLE" then
			return true
		end
	end
	return false
end

local function SampleSettings(db, overrides)
	return setmetatable({
		Get = function(_, key, default)
			if overrides[key] ~= nil then return overrides[key] end
			return db:Get(key, default)
		end,
	}, { __index = db })
end

local function FindChoice(choices, value)
	for index, candidate in ipairs(choices and choices.values or {}) do
		if value == candidate then return choices.labels[index] end
	end
end

local function GetAlternate(guide, control, current, default)
	local choices = control.BFL_ComparisonChoices
	if default ~= current and FindChoice(choices, default) then
		for index, value in ipairs(choices.values) do
			if value == default and (not choices.isOptionEnabled or choices.isOptionEnabled(value, index)) then return value end
		end
	end
	for index, value in ipairs(choices and choices.values or {}) do
		if value ~= current and (not choices.isOptionEnabled or choices.isOptionEnabled(value, index)) then
			return value
		end
	end
	local range = control.BFL_ComparisonRange
	if range then
		if type(default) == "number" and default ~= current and default >= range[1] and default <= range[2] then return default end
		return current ~= range[2] and range[2] or range[1]
	end
	if guide.examples then
		for _, value in ipairs(guide.examples) do
			if tostring(value) ~= tostring(current) then return value end
		end
	end
	if control.colorButton and type(current) == "table" then
		local alternate = current.b == 1 and { r = 1, g = 0.7, b = 0.2 } or { r = 0.2, g = 0.8, b = 1 }
		alternate.a = current.a or 1
		return alternate
	end
end

function Review:GetComparison()
	local entry = self.guideEntry
	if not (entry and entry.showComparison) then return end
	local guide = entry[4]
	local row = self.guideRow
	local control = guide and guide.control or row
	local db = BFL:GetModule("DB")
	if not (guide and control and db) then return end
	local current
	if guide.read then
		current = guide.read()
	elseif guide.orderFrom then
		current = guide.orderFrom
	elseif guide.theme == true then
		current = BFL:GetEffectiveTheme()
	elseif guide[1] == "friendsFrameStyle" then
		current = BFL:GetModule("FriendsUI"):GetEffectiveStyle()
	elseif guide.tags then
		local tags = BFL:GetModule("FriendTags")
		if not tags then return end
		current = tags:GetSetting(guide[1])
	else
		current = db:Get(guide[1])
	end
	if guide.valueAliases then current = guide.valueAliases[current] or current end
	if guide.binary or control.checkBox then return guide, control, db, false, true, true end
	local choices = control.BFL_ComparisonChoices
	if choices then
		if current == nil and control.BFL_ComparisonIsSelected then
			for _, value in ipairs(choices.values or {}) do
				if control.BFL_ComparisonIsSelected(value) then
					current = value
					break
				end
			end
		end
	elseif control.BFL_ComparisonRange and control.GetValue and not guide.windowFont then
		current = control:GetValue()
	elseif control.Input and not guide.read then
		current = control.Input:GetText()
	elseif control.colorButton then
		current = control.currentColor
	end
	if current == nil then return end
	local alternate = self.comparisonValue
	if alternate == nil then alternate = GetAlternate(guide, control, current, db:GetScalarDefault(guide[1])) end
	if alternate == current then alternate = GetAlternate(guide, control, current, db:GetScalarDefault(guide[1])) end
	if alternate ~= nil then return guide, control, db, current, alternate, false end
end

function Review:QueueComparison()
	if self.comparisonTimer then return end
	self.comparisonTimer = C_Timer.NewTimer(0, function()
		self.comparisonTimer = nil
		if self.active then self:LayoutSettingHelp() end
	end)
end

function Review:InvalidateEditorRuleComparison()
	local guide = self.guideEntry and self.guideEntry[4]
	if guide and guide.filterEditor and guide.patch then
		if self.pinnedGuideID then
			self.comparisonValue = nil
			return
		end
		self.guideRow, self.guideEntry, self.guideEntries, self.comparisonValue = nil, nil, nil, nil
		self.markComparison = nil
	end
end

local function ReleaseComparisonTooltip(lane)
	if not lane.tooltip then return end
	BFL.BrokerUtils.ReleaseSettingsTooltip(lane.tooltip)
	lane.tooltip = nil
end

function Review:ComparisonLane(index, content)
	self.comparisonLanes = self.comparisonLanes or {}
	local lane = self.comparisonLanes[index]
	if not lane then
		lane = CreateFrame("Frame", nil, content)
		lane.title = Label(lane, "BetterFriendlistFontHighlightSmall", "")
		lane.title:SetPoint("TOPLEFT")
		lane.widgets = {}
		lane.tooltipKey = "BFLSettingsCompare" .. index
		self.comparisonLanes[index] = lane
	end
	lane.renderer = lane.renderer or BFL:GetModule("FriendsList"):CreateSettingsSampleContext(lane)
	return lane
end

local brokerComparisonColumns = {
	brokerShowClassIcons = "Character",
	brokerNicknameColor = "Nickname",
	brokerCharacterColor = "Character",
	brokerZoneColor = "Zone",
	brokerRealmColor = "Realm",
	brokerNotesColor = "Notes",
	guildBrokerHideLevelAtMax = "Level",
	guildBrokerRankColor = "Rank",
	guildBrokerNicknameColor = "Nickname",
	guildBrokerZoneColor = "Zone",
	guildBrokerNoteColor = "Note",
	guildBrokerOfficerNoteColor = "OfficerNote",
}

local guildSortColumns = {
	name = "Name", rank = "Rank", level = "Level", class = "Class", zone = "Zone", nickname = "Nickname",
}

function Review:RenderComparisonTooltip(lane, settings, width, top, guide)
	local guild = self.route == "guildBroker"
	local broker = GetBrokerPreviewModule(guild)
	if not broker then return top end
	if not lane.tooltipSurface then
		lane.tooltipSurface = CreateFrame("Frame", nil, lane)
		lane.tooltipSummary = Label(lane, "BetterFriendlistFontHighlightSmall", "")
	end
	local surface = lane.tooltipSurface
	surface:ClearAllPoints()
	surface:SetPoint("TOP", lane, "TOP", 0, -top)
	surface:SetSize(width, 1)
	surface:Show()
	local key = guide[1]
	local hints = key == "brokerShowHints" or key == "guildBrokerShowHints"
	local groupAlignment = key == "brokerGroupHeaderAlign"
	local groups = groupAlignment or key == "brokerSeparatorColor" or key == "brokerTooltipMode"
		or key == "guildBrokerGroupMode"
	local summary = key == "guildBrokerFilter"
	local columns = {}
	local targetColumn = brokerComparisonColumns[key] or guide.identity
	if guide.columnSetting then
		local _, _, _, _, alternate = self:GetComparison()
		columns[guide.order[alternate or guide.orderFrom]] = true
	elseif targetColumn then
		if key ~= "brokerShowClassIcons" then
			columns[targetColumn == "Name" and (guild and "Class" or "Character") or "Name"] = true
		end
	else
		columns.Name = true
		if not guild and not hints then columns.Character = true end
	end
	if targetColumn then columns[targetColumn] = true end
	if key == "guildBrokerSortMode" then
		local _, _, _, current, alternate = self:GetComparison()
		columns[guildSortColumns[current] or "Name"] = true
		columns[guildSortColumns[alternate] or "Name"] = true
	end
	if key == "guildBrokerFilter" then columns.LastOnline = true end

	local sampleOptions = {}
	local prefix = guild and "guildBrokerShowCol" or "brokerShowCol"
	for column in pairs(columns) do
		local setting = prefix .. column
		if key ~= setting then sampleOptions[setting] = true end
	end
	if key == "brokerTooltipMode" then sampleOptions.brokerShowHints = false end
	if guild then
		sampleOptions.guildBrokerExcludeSelf = false
		if key ~= "guildBrokerFilter" then sampleOptions.guildBrokerFilter = "all" end
	else
		sampleOptions.quickFilter = "all"
	end

	local sample
	if guild then
		lane.guildSample = lane.guildSample or BFL.LegacySettingsSocialSamples:BuildGuildBrokerSample(true)
		sample = lane.guildSample
	else
		if not lane.renderer then return end
		lane.renderer:UpdateSettingsCache()
		sample = BuildFriendsBrokerSample(lane.renderer)
		if key == "brokerUseCustomFontForNonLatin" then
			local friend = sample.friends[1]
			friend.gameAccountInfo.characterName = "青柳"
			friend.characterName = "青柳"
			friend.gameAccountInfo.areaName = "森林"
			friend.area = "森林"
		end
	end
	sample.settings = setmetatable(sampleOptions, { __index = settings })
	sample.comparison = {
		width = width, columns = columns, hints = hints, groups = groups, groupAlignment = groupAlignment,
		summary = summary, rowBudget = guild and (groups and 2 or 3) or 1,
	}
	sample.tooltip, sample.tooltipKey = lane.tooltip, lane.tooltipKey
	local tooltip, _, _, summaryText = broker:RenderSettingsSample(surface, sample)
	lane.tooltip = tooltip
	sample.tooltip, sample.settings, sample.comparison = nil, nil, nil
	if not tooltip then return top end
	local tooltipWidth, tooltipHeight = tooltip:GetSize()
	surface:SetSize(tooltipWidth, tooltipHeight)
	local label = lane.tooltipSummary
	label:SetShown(summaryText ~= nil)
	if summaryText then
		label:ClearAllPoints()
		label:SetPoint("TOP", surface, "BOTTOM", 0, -4)
		label:SetJustifyH("CENTER")
		label:SetWidth(width)
		label:SetText(summaryText)
	end
	return top + tooltipHeight + (summaryText and label:GetStringHeight() + 4 or 0) + 10
end

local function RenderOutcomeLines(lane, lines, width, top)
	local content = lane.outcomeSample
	if not content then
		content = CreateFrame("Frame", nil, lane, "BackdropTemplate")
		content:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Buttons\\WHITE8X8",
			edgeSize = 1,
		})
		content.lines = {}
		lane.outcomeSample = content
	end

	local engine = BFL:GetModule("SkinEngine")
	local colors = engine and engine.colors or BFL.DefaultSkinColors
	content:SetBackdropColor(unpack(colors.popup))
	content:SetBackdropBorderColor(unpack(colors.borderSoft))
	content:ClearAllPoints()
	content:SetPoint("TOPLEFT", lane, "TOPLEFT", 0, -top)
	content:SetWidth(width)
	local height = 8
	for index, text in ipairs(lines) do
		local line = content.lines[index] or Label(content, "GameTooltipText", "")
		content.lines[index] = line
		line:ClearAllPoints()
		line:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -height)
		line:SetWidth(width - 16)
		line:SetText(text)
		line:SetTextColor(unpack(index == 1 and colors.gold or colors.text))
		line:Show()
		height = height + line:GetStringHeight() + 3
	end
	for index = #lines + 1, #content.lines do content.lines[index]:Hide() end
	content:SetHeight(height + 4)
	content:Show()
	return top + content:GetHeight() + 8
end

local function GetPrivacyComparisonLines(guide, value)
	local sample = BFL.LegacySettingsSocialSamples
	local lines = { sample:CharacterName("SETTINGS_LEGACY_SAMPLE_ONLINE") }
	local key = guide[1]
	if guide.privacy == "notes" then
		local memory = BFL:GetModule("ContactMemory")
		local streamer = key == "hideInStreamerMode"
		if streamer then lines[1] = "Aster#1234" end
		local shown = streamer and memory:IsPrivateNoteVisible(value, true) or not streamer and value
		if shown then
			memory:AddTooltipSummaryLines({
				AddLine = function(_, text)
					if text ~= "" and text ~= " " then lines[#lines + 1] = text end
				end,
			}, { title = Text("CONTACT_MEMORY_TOOLTIP_TITLE"), note = Text("SETTINGS_COMPARE_SAMPLE_NOTE") })
		end
	elseif key ~= "enabled" or value then
		local characters = BFL:GetModule("KnownCharacters")
		local count = key == "maxTooltipCharacters" and value or 4
		local entries = {}
		for index, name in ipairs({ "SETTINGS_LEGACY_SAMPLE_LONG", "SETTINGS_LEGACY_SAMPLE_OFFLINE", "SETTINGS_LEGACY_SAMPLE_FOURTH",
			"SETTINGS_LEGACY_SAMPLE_FIFTH", "SETTINGS_LEGACY_SAMPLE_ONLINE" }) do
			if index ~= 1 or key ~= "observeBattleNet" or value then
				entries[#entries + 1] = { name = sample:CharacterName(name), source = index == 1 and "observed" or "manual",
					lastSeen = time() - 2 * 3600 }
			end
		end
		for _, line in ipairs(characters:FormatTooltipLines(entries, count)) do
			lines[#lines + 1] = line
		end
	end

	return lines
end

local function GetOutcomeComparisonLines(guide, settings, value)
	local name = BFL.LegacySettingsSocialSamples:CharacterName("SETTINGS_LEGACY_SAMPLE_ONLINE")
	local kind = guide.outcome
	if guide.tags then
		local tags = BFL:GetModule("FriendTags")
		local tagSettings = setmetatable({ enabled = true, [guide[1]] = value }, { __index = tags:GetSettings() })
		if guide[1] == "maxTooltipChips" then tagSettings.showTooltipChips = true end
		local customName = Text("SETTINGS_LEGACY_SAMPLE_ZONE")
		local examples = tags:CreateSettingsTagExamples(customName, guide[1] == "maxTooltipChips")
		local heading = name
		if kind == "broker" then heading = Text("BROKER_TITLE") .. "  ·  " .. name end
		if kind == "search" then
			local target = guide[1] == "includeBlizzardTagsInSearch" and examples[1] or examples[#examples]
			heading = (SEARCH or Text("MENU_SHOW_SEARCH")) .. "  ·  " .. target.name
			return { heading, tags:GetSettingsSampleTagText(kind, tagSettings, { target }) and name or NONE }
		end
		return { heading, tags:GetSettingsSampleTagText(kind, tagSettings, examples) }
	elseif kind == "blizzardMenu" then
		local lines = { "BetterFriendlist", Text("MENU_SETTINGS") }
		if value then lines[#lines + 1] = Text("MENU_SHOW_BLIZZARD") end
		return lines
	elseif kind == "whisper" then
		local list = setmetatable({ settingsSampleDB = settings }, { __index = BFL:GetModule("FriendsList") })
		local mode = list:GetClickWhisperMode()
		local action = mode and Text("WHO_DOUBLE_CLICK_WHISPER") or Text("WHO_TOOLTIP_HINT_CLICK")
		local binding = mode == "single" and "SETTINGS_FRIENDLIST_CLICK_WHISPER_MODE_SINGLE"
			or "SETTINGS_FRIENDLIST_CLICK_WHISPER_MODE_DOUBLE"
		return { name, mode and Text(binding) .. " - " .. action or action }
	elseif kind == "whoHistory" then
		local queries = {}
		for index = 1, BFL:GetModule("WhoSearches"):GetHistoryLimitCap() do
			queries[index] = ("n-%q %d-%d"):format(name, index, index + 5)
		end
		local lines = { Text("WHO_RECENT_SEARCHES") }
		for _, query in ipairs(BFL:GetModule("WhoSearches"):GetSettingsHistorySample(settings, queries)) do
			lines[#lines + 1] = query
		end
		return lines
	elseif kind == "globalSync" then
		local realm = Text("SETTINGS_LEGACY_SAMPLE_REALM")
		local other = BFL.LegacySettingsSocialSamples:CharacterName("SETTINGS_LEGACY_SAMPLE_LONG")
		local key = guide[1]
		if key == "showDeletedFriends" then
			return { Text("SETTINGS_GLOBAL_SYNC_HEADER"), name .. "  ·  " .. realm,
				value and (other .. "  ·  " .. realm .. "  ·  " .. Text("SETTINGS_GLOBAL_SYNC_SHOW_DELETED_TITLE")) or nil }
		elseif key == "enableGlobalSyncDeletion" then
			return { Text("SETTINGS_GLOBAL_SYNC_HEADER"), other .. "  →  " .. (value and Text("DIALOG_REMOVE_FRIEND_CONFIRMATION"):format(other) or realm) }
		end
		return { Text("SETTINGS_GLOBAL_SYNC_HEADER"), name .. "  ·  " .. realm,
			other .. "  →  " .. (value and Text("BUTTON_ADD_FRIEND") or Text("STATUS_DISABLED")) }
	elseif kind == "groupNotes" then
		local note = Text("SETTINGS_COMPARE_SAMPLE_NOTE")
		if value then
			note = BFL:GetModule("NoteSync"):BuildNoteWithGroups(note, { Text("GROUP_FAVORITES") }, 127)
		end
		return { name, note }
	elseif kind == "menuBridge" then
		return { name, Text("WHO_DOUBLE_CLICK_WHISPER"), value and Text("SETTINGS_EXTERNAL_MENU_BRIDGE") or nil }
	elseif kind == "welcome" then
		local lines = { CHAT or Text("SETTINGS_SHOW_WELCOME_MESSAGE") }
		if value then lines[2] = BFL:GetWelcomeMessage() end
		return lines
	elseif kind == "debug" then
		return { CHAT or Text("SETTINGS_DEBUG_PRINT"), value and Text("DEBUG_ENABLED") or nil }
	elseif kind == "beta" then
		local lines = { Text("MENU_SETTINGS") }
		if value then
			lines[2] = Text("SETTINGS_TAB_FILTER_SORT")
			if BFL.IsRetail then lines[3] = Text("SETTINGS_ENABLE_GUILD_TAB") end
		end
		return lines
	elseif kind == "settingsEntry" then
		return { Text("MENU_SETTINGS"), value and Text("SETTINGS_ENABLE_SETTINGS_CENTER") or Text("SETTINGS_LEGACY_HOME_INTRO") }
	elseif kind == "filterOrder" then
		local lines = { Text("SETTINGS_TAB_FILTER_SORT") }
		local entries = {}
		for _, entry in ipairs(guide.menuEntries) do entries[entry.id] = entry end
		for _, id in ipairs(settings:Get("menuOrder")) do
			local entry = entries[id]
			if entry.visible or id == guide.order[guide.orderFrom] then
				lines[#lines + 1] = BFL.FormatIcon(entry.icon, 16) .. "  " .. entry.name
			end
		end
		return lines
	elseif kind == "filterMenu" then
		local entry = guide.readEntry and guide.readEntry() or guide.entry
		local name = guide[1] == "name" and value or entry.name
		local icon = guide[1] == "icon" and value or entry.icon
		if guide.fallbackName and not name:find("%S") then name = guide.fallbackName end
		return { Text("SETTINGS_TAB_FILTER_SORT"), BFL.FormatIcon(icon, 16) .. "  " .. name }
	elseif kind == "brokerClick" then
		local labels = {
			toggle = "BROKER_CLICK_TOGGLE", friends = "BROKER_CLICK_FRIENDS", settings = "BROKER_CLICK_SETTINGS",
			guild_tab = "GUILD_BROKER_ACTION_GUILD_FRAME", guild_frame = "GUILD_BROKER_ACTION_GUILD_FRAME",
		}
		return { Text(guide[1] == "guildBrokerClickAction" and "GUILD_BROKER_TITLE" or "BROKER_TITLE"), Text(labels[value]) }
	end
	return GetPrivacyComparisonLines(guide, value)
end

local function BuildTagGroupComparison(renderer, entry, tags, settings)
	local data = {}
	local sampleTags = tags:CreateSettingsTagExamples()
	local first, second = sampleTags[1], sampleTags[2]
	entry.friend.settingsTagDefinitions = { first, second }
	if not settings.enableDynamicTagGroups then return { entry } end
	if not renderer:PassesDynamicTagGroupFilter(entry.friend, settings.dynamicTagGroupFilter) then
		local row = {}
		for key, value in pairs(entry) do row[key] = value end
		row.groupId = "nogroup"
		return { { groupId = "nogroup", name = Text("GROUP_NO_GROUP"), count = 1,
			onlineCount = entry.friend.connected and 1 or 0, totalCount = 1, collapsed = false,
			exampleFriends = { row } } }
	end

	local groups, groupByTag = {}, {}
	for _, tag in ipairs({ first, second }) do
		local id = "tag:" .. tag.id
		groupByTag[tag.id] = id
		groups[id] = { groupId = id, name = tag.name, tagProfile = tag.chipProfile, virtualTagGroup = true,
			count = 1, onlineCount = entry.friend.connected and 1 or 0, totalCount = 1, collapsed = false }
	end
	local matching = {}
	renderer:AppendDynamicTagGroups(entry.friend.settingsTagDefinitions, groupByTag, groups, {}, matching,
		settings.prioritizeDynamicTagGroups)
	for _, id in ipairs(matching) do
		local friendRow = {}
		for key, value in pairs(entry) do friendRow[key] = value end
		friendRow.groupId = id
		groups[id].exampleFriends = { friendRow }
		data[#data + 1] = groups[id]
	end
	return data
end

function Review:RenderComparisonLane(lane, guide, db, value, width, top)
	if lane.tableSampleHeader then lane.tableSampleHeader:Hide() end
	local overrides = { [guide[1]] = value }
	for key, sampleValue in pairs(guide.sampleOverrides or {}) do overrides[key] = sampleValue end
	if guide.order then
		local order = { unpack(guide.order) }
		table.insert(order, value, table.remove(order, guide.orderFrom))
		overrides[guide[1]] = order
		if guide.columnSetting then overrides[guide.columnSetting] = true end
	end
	if self.route == "guildBroker" and type(value) == "table" and value.r ~= nil then
		-- The color controls return named components, while Guild Broker uses RGB arrays.
		overrides[guide[1]] = { value.r, value.g, value.b }
	end
	if guide[1] == "guildBrokerNicknameColor" then
		if guide.guildNicknameClassColor then
			-- False shadows an inherited custom color and requests class coloring.
			if value then
				overrides[guide[1]] = false
			else
				overrides[guide[1]] = { 1, 1, 1 }
			end
		end
		overrides.guildBrokerShowColNickname = true
	end
	local prerequisite = guide.prerequisite
	if prerequisite then overrides[prerequisite[1]] = prerequisite[2] end
	if guide.group and guide.group ~= true then overrides.quickFilter = "all" end
	if guide.group == "recentlyadded" and guide[1] ~= "hideEmptyGroups" then
		overrides.hideEmptyGroups = false
		if guide[1] == "enableRecentlyAddedGroup" then
			overrides.recentlyAddedDurationUnit, overrides.recentlyAddedDurationValue = "days", 7
		end
	end
	local settings = SampleSettings(db, overrides)
	local samples = BFL.LegacySettingsSocialSamples
	samples:Hide(lane)
	if lane.headerSample then lane.headerSample:Hide() end
	if lane.brokerDisplay then lane.brokerDisplay:Hide() end
	if lane.themeSample then lane.themeSample:Hide() end
	if lane.geometrySample then lane.geometrySample:Hide() end
	if lane.outcomeSample then lane.outcomeSample:Hide() end
	if lane.filterMenuLine then lane.filterMenuLine:Hide() end
	if lane.windowFontSample then lane.windowFontSample:Hide() end
	if not guide.brokerTooltip then
		ReleaseComparisonTooltip(lane)
		if lane.tooltipSurface then lane.tooltipSurface:Hide(); lane.tooltipSummary:Hide() end
	end
	if guide.privacy or guide.outcome then
		for _, widget in ipairs(lane.widgets) do widget:Hide() end
		return RenderOutcomeLines(lane, GetOutcomeComparisonLines(guide, settings, value), width, top)
	end
	if guide.windowFont then
		for _, widget in ipairs(lane.widgets) do widget:Hide() end
		local button = guide.windowFont == "ActionButton"
		if not lane.windowFontSample then
			lane.windowFontSample = CreateFrame("Frame", nil, lane)
			lane.windowFontSample.title = Label(lane.windowFontSample, "GameFontNormal", "BetterFriendlist")
			lane.windowFontSample.title:SetPoint("TOPLEFT")
			lane.windowFontSample.button = CreateFrame("Button", nil, lane.windowFontSample, "UIPanelButtonTemplate")
			lane.windowFontSample.button:SetSize(240, 30)
			lane.windowFontSample.button:SetPoint("TOPLEFT")
			lane.windowFontSample.button:SetText(ADD_FRIEND)
		end
		local sample = lane.windowFontSample
		sample:SetPoint("TOPLEFT", 0, -top)
		sample:SetSize(width, 36)
		sample:Show()
		sample.title:SetShown(not button)
		sample.title:SetWidth(width)
		sample.title:SetWordWrap(false)
		sample.button:SetShown(button)
		sample.button:SetWidth(math.min(280, width))
		local target = button and sample.button:GetFontString() or sample.title
		local face = settings:Get("font" .. guide.windowFont, "")
		local size = settings:Get("fontSize" .. guide.windowFont, 0)
		local nativePath, nativeSize, flags = BFL.FontManager:GetWindowFontDefaults(guide.windowFont)
		BFL.FontManager:ApplyWindowTextFont(target, face ~= "" and BFL.FontManager:ResolveFontPath(face) or nativePath,
			size > 0 and size or nativeSize, flags, face ~= "")
		return top + 42
	end
	if guide.geometry then
		for _, widget in ipairs(lane.widgets) do widget:Hide() end
		return BFL:GetModule("LegacySettingsStyle"):RenderGeometryComparison(lane, guide, value, width, top)
	end
	if guide.theme then
		for _, widget in ipairs(lane.widgets) do widget:Hide() end
		if guide.themeToggle then value = value and "elvui" or "blizzard" end
		return BFL:GetModule("LegacySettingsStyle"):RenderThemeComparison(lane, guide, value, width, top)
	end
	if guide.brokerTooltip then
		for _, widget in ipairs(lane.widgets) do widget:Hide() end
		if self.route == "broker" and guide[1] ~= "brokerTooltipMode" then overrides.brokerTooltipMode = "advanced" end
		return self:RenderComparisonTooltip(lane, setmetatable(overrides, { __index = db:Get() }), width, top, guide)
	end
	if guide.brokerLine then
		for _, widget in ipairs(lane.widgets) do widget:Hide() end
		local broker = GetBrokerPreviewModule(self.route == "guildBroker")
		if not broker then return top end
		local visualSettings = setmetatable(overrides, { __index = db:Get() })
		local display, icon = broker:RenderSettingsDisplaySample(visualSettings, Text("SETTINGS_LEGACY_SAMPLE_REALM"))
		if value == false and (guide[1] == "brokerEnabled" or guide[1] == "guildBrokerEnabled") then
			display, icon = Text("STATUS_DISABLED"), nil
		end
		lane.brokerDisplay = lane.brokerDisplay or Label(lane, "BetterFriendlistFontHighlightSmall", "")
		lane.brokerDisplay:SetPoint("TOPLEFT", 0, -top)
		lane.brokerDisplay:SetWidth(width)
		lane.brokerDisplay:SetText((icon and ("|T" .. icon .. ":16:16|t  ") or "") .. display)
		lane.brokerDisplay:Show()
		return top + lane.brokerDisplay:GetStringHeight() + 10
	end
	if guide.header then
		if guide[1] == "friendsFrameStyle" then overrides.sampleInterfaceStyle = value end
		for _, widget in ipairs(lane.widgets) do widget:Hide() end
		local streamerActive = guide.header == "streamer"
			and (guide[1] ~= "streamerModeActive" or value == true)
		return top + Review.RenderHeaderSample(lane, width, settings, top, streamerActive) + 5
	end
	if guide.social then
		for _, widget in ipairs(lane.widgets) do widget:Hide() end
		return samples:Show(guide.social, lane, width, settings, 220, true, top, guide)
	end
	local renderer = lane.renderer
	if not renderer then return end
	renderer.settingsSampleDB = settings
	renderer.settingsSampleStreamerMode = guide.streamer
	local tags = guide.tags and BFL:GetModule("FriendTags")
	if tags then
		local tagOverrides = { [guide[1]] = value }
		if guide[1] ~= "enabled" then tagOverrides.enabled = true end
		if guide[1] ~= "showRowChips" then tagOverrides.showRowChips = true end
		if guide[1] == "chipsPerLine" then tagOverrides.maxRowChips = 20 end
		if guide.tagGroups then
			if guide[1] ~= "enableDynamicTagGroups" then tagOverrides.enableDynamicTagGroups = true end
			if guide[1] ~= "prioritizeDynamicTagGroups" then tagOverrides.prioritizeDynamicTagGroups = false end
			if guide[1] ~= "hideDynamicGroupTagChip" then tagOverrides.hideDynamicGroupTagChip = false end
			if guide[1] ~= "hideAllDynamicGroupTagChips" then tagOverrides.hideAllDynamicGroupTagChips = false end
		end
		renderer.settingsSampleTagSettings = setmetatable(tagOverrides, { __index = tags:GetSettings() })
		if guide[1] ~= "compactRowMode" then overrides.compactMode = false end
		overrides.infoFormatPreset = "default"
	end
	renderer.settingsCacheVersion = false
	wipe(renderer.displayNameCache)
	renderer:UpdateSettingsCache()

	local filterExample = guide.filterEditor or guide[1] == "quickFilter"
	local friends = BuildFriends(renderer, guide.group ~= nil or guide.filterEditor ~= nil, filterExample, guide.tags)
	if filterExample then PrepareFilterSamples(friends) end
	local data = { friends[guide.friend or 1] }
	if guide.selfExample and value then table.insert(data, 1, { selfExample = true }) end
	if guide.titleFriend then
		local friend = data[1].friend
		local friendLevels = Enum and Enum.BattleNetFriendLevel
		friend.friendLevel = friendLevels and friendLevels.Title
		friend.accountName = friends[2].friend.characterName
		friend.battleTag, friend.gameAccounts, friend.numGameAccounts = nil, nil, 1
	end
	if guide.tagGroups then
		data = BuildTagGroupComparison(renderer, friends[guide.friend or 2], tags, renderer.settingsSampleTagSettings)
	elseif guide.filterEditor then
		local registry = BFL:GetModule("FilterSortRegistry")
		local secondary = db:Get("secondarySort", registry.FALLBACK_SECONDARY_SORT)
		data = {}
		local ast, chain
		if guide.patch then
			ast, chain = guide.patch(value)
		end
		if guide.filterEditor == "sorter" then
			local tertiary = db:Get("enableTertiarySort", false) and db:Get("tertiarySort", "none")
			local plan = chain and registry:CreateSettingsSortPlan(chain, secondary, tertiary)
				or registry:CreateSortPlan(value and guide.entryID or registry.FALLBACK_PRIMARY_SORT, secondary, true, tertiary)
			data = friends
			table.sort(data, function(a, b) return registry:CompareFriendsWithSortPlan(a.friend, b.friend, plan) end)
		else
			for _, item in ipairs(friends) do
				local included
				if ast then
					included = registry:EvaluateSettingsFilterAST(ast, item.friend)
				else
					included = not value or registry:EvaluateQuickFilter(guide.entryID, item.friend)
				end
				if included then data[#data + 1] = item end
			end
		end
	elseif guide.groupOrder then
		local groups = { unpack(guide.groupOrder) }
		local moved = table.remove(groups, guide.read())
		table.insert(groups, value, moved)
		data = {}
		for index, name in ipairs(groups) do
			data[index] = { groupId = "bfl_settings_group", name = index .. ". " .. name, count = 1,
				onlineCount = 1, totalCount = 1, collapsed = true }
		end
	elseif guide.groupEditorName then
		local colors = setmetatable({ [guide[1]] = value }, { __index = guide.groupEditorColors })
		data = { { groupId = "bfl_settings_group", name = guide.groupEditorName, count = 4,
			onlineCount = 7, totalCount = 10, collapsed = true, sampleColors = colors } }
	elseif guide.group then
		if self.route == "headers" then
			data = { {
				groupId = "bfl_settings_group", name = Text("SETTINGS_LEGACY_SAMPLE_ZONE"),
				count = 4, onlineCount = 7, totalCount = 10, collapsed = true,
			} }
		else
			local groups = BuildGroups(settings, friends, true, nil, renderer)
			data = {}
			for _, group in ipairs(groups) do
				if (guide.group == true and group.groupId ~= "nogroup") or group.groupId == guide.group then
					data[#data + 1] = group
				end
			end
		end
	end

	local count = 0
	local function Place(entry)
		count = count + 1
		local widget = renderer:RenderSettingsSample(lane, lane.widgets, count, entry, width)
		widget:ClearAllPoints()
		widget:SetPoint("TOPLEFT", 0, -top)
		widget:Show()
		top = top + widget:GetHeight()
	end
	if lane.filterMenuLine then lane.filterMenuLine:Hide() end
	if guide.entry and guide.filterEditor then
		local label = lane.filterMenuLine or Label(lane, "GameTooltipText", "")
		lane.filterMenuLine = label
		label:SetPoint("TOPLEFT", 0, -top)
		label:SetWidth(width)
		label:SetText(value and (BFL.FormatIcon(guide.entry.icon, 16) .. "  " .. guide.entry.name) or Text("STATUS_DISABLED"))
		label:Show()
		top = top + label:GetStringHeight() + 5
	end
	local tableView = GetTableSampleView(data)
	if tableView then
		local header = tableView:RenderSettingsSampleHeader(lane, width)
		header:ClearAllPoints()
		header:SetPoint("TOPLEFT", 0, -top)
		top = top + header:GetHeight() + 2
	end
	for _, entry in ipairs(data) do
		Place(entry)
		for _, member in ipairs(entry.exampleFriends or {}) do Place(member) end
	end
	for index = count + 1, #lane.widgets do lane.widgets[index]:Hide() end
	if count == 0 then
		lane.empty = lane.empty or Label(lane, "BetterFriendlistFontHighlightSmall", NONE)
		lane.empty:SetPoint("TOPLEFT", 0, -top)
		lane.empty:SetWidth(width)
		lane.empty:Show()
		top = top + lane.empty:GetStringHeight()
	elseif lane.empty then
		lane.empty:Hide()
	end
	renderer.settingsSampleDB = nil
	renderer.settingsSampleTagSettings = nil
	return top + 10
end

function Review:SetComparisonValue(value)
	self.comparisonValue = value
	self:QueueComparison()
end

function Review:LayoutComparisonEditor(control, guide, value, width, y)
	local components = BFL.SettingsComponents
	local content = self.hoverHelp.content
	local caption = Text("SETTINGS_COMPARE_ALTERNATE")
	local range = control.BFL_ComparisonRange
	local editor, reset
	if range then
		editor = self.comparisonSlider or components:CreateSlider(content, caption, 0, 1, 0, tostring, function(value)
			if not self.comparisonEditorUpdating then self:SetComparisonValue(value) end
		end, 140)
		self.comparisonSlider = editor
		reset = function()
			local min, max, format = range[1], range[2], range[3]
			local step = control.Slider.stepSize or 1
			if step <= 0 then step = 1 end
			editor.Slider:Init(value, min, max, math.max(1, math.floor((max - min) / step + 0.5)), {})
			editor.ValueLabel:SetText(format(value))
		end
	elseif control.Input and guide.examples then
		editor = self.comparisonInput or components:CreateInput(content, caption, "", function(value)
			if self.comparisonEditorUpdating or self.comparisonInput ~= self.comparisonEditor then return end
			local entry = self.guideEntry and self.guideEntry[4]
			if not (entry and entry.examples and self.comparisonInput.BFL_ComparisonEntry == self.guideEntry) then return end
			if entry.parse then
				value = entry.parse(value)
				if value == nil then return end
			elseif type(entry.examples[1]) == "number" then
				value = tonumber(value)
				if not value then return end
				local bounds = control.BFL_GeometryInputRange or entry.inputRange
				if bounds then
					value = math.max(bounds[1], math.min(bounds[2], value))
					if not bounds[3] then value = math.floor(value + 0.5) end
				else
					value = math.max(1, math.floor(value))
				end
				self.comparisonInput.Input:SetText(tostring(value))
			end
			self:SetComparisonValue(value)
		end, math.min(260, math.floor(width * 0.56)))
		self.comparisonInput = editor
		reset = function() editor.Input:SetText(tostring(value)) end
	elseif guide.icon then
		editor = self.comparisonIcon
		if not editor then
			editor = components:CreateButton(content, Text("ICON_SELECTOR_TITLE"), function()
				local entry = self.guideEntry
				self.comparisonIconEntry = entry
				BFL.ShowIconSelector(editor, editor.BFL_ComparisonIcon, function(icon)
					if self.comparisonEditor ~= editor or self.guideEntry ~= entry then return end
					self.comparisonIconEntry = nil
					self:SetComparisonValue(icon)
				end, { anchorFrame = self.frame })
			end)
			self.comparisonIcon = editor
		end
		reset = function() editor.BFL_ComparisonIcon = value end
	elseif control.colorButton and type(value) == "table" then
		editor = self.comparisonColor
		if not editor then
			editor = components:CreateColorPicker(content, caption, value)
			self.comparisonColor = editor
			editor.colorButton:SetScript("OnClick", function()
				if not BFL.ShowColorPicker then return end
				local entry = self.guideEntry
				local initial = editor.currentColor
				local function Apply(r, g, b, a)
					if self.comparisonEditor ~= editor or self.guideEntry ~= entry then return end
					editor:SetColor(r, g, b, a)
					self:SetComparisonValue({ r = r, g = g, b = b, a = a })
				end
				BFL.ShowColorPicker(initial.r, initial.g, initial.b, initial.a or 1, Apply, Apply)
			end)
		end
		reset = function() editor:SetColor(value.r, value.g, value.b, value.a or 1) end
	end
	if self.comparisonEditor and self.comparisonEditor ~= editor then
		self.comparisonEditorUpdating = true
		self.comparisonEditor:Hide()
		self.comparisonEditorUpdating = false
	end
	self.comparisonEditor = editor
	if not editor then return y end
	if editor.BFL_ComparisonEntry ~= self.guideEntry then
		self.comparisonEditorUpdating = true
		reset()
		self.comparisonEditorUpdating = false
		editor.BFL_ComparisonEntry = self.guideEntry
	elseif range then
		editor.ValueLabel:SetText(range[3](value))
	elseif guide.icon then
		reset()
	end
	editor:ClearAllPoints()
	editor:SetPoint("TOPLEFT", 0, -y)
	editor:SetWidth(width)
	editor:Show()
	return y + editor:GetHeight() + 8
end

function Review:RenderSettingComparison(width, top)
	local guide, control, db, current, alternate, binary = self:GetComparison()
	if not guide then
		for _, lane in ipairs(self.comparisonLanes or {}) do
			ReleaseComparisonTooltip(lane)
			lane:Hide()
		end
		if self.comparisonPicker then self.comparisonPicker:Hide() end
		if self.comparisonEditor then
			local editor = self.comparisonEditor
			self.comparisonEditor = nil
			editor:Hide()
		end
		return top
	end
	local content = self.hoverHelp.content
	local choices = control.BFL_ComparisonChoices
	local range = control.BFL_ComparisonRange
	local function ValueText(value)
		if range then return range[3](value) end
		if choices and choices.getSelectionText and value == current then return choices.getSelectionText() end
		if guide.icon or type(value) == "table" then return "" end
		return FindChoice(choices, value) or tostring(value)
	end
	local bottom = top

	local picker = self.comparisonPicker
	if not binary and choices then
		local pickerWidth = math.max(40, math.min(width - 16, 260))
		picker = picker or BFL.SettingsComponents:CreateModernDropdown(content, pickerWidth)
			or BFL.CreateDropdown(content, nil, pickerWidth)
		self.comparisonPicker = picker
		picker.BFL_ComparisonSelection = alternate
		local options = { labels = {}, values = {} }
		for index, value in ipairs(choices.values or {}) do
			if value ~= current and (not choices.isOptionEnabled or choices.isOptionEnabled(value, index)) then
				options.labels[#options.labels + 1] = choices.labels[index]
				options.values[#options.values + 1] = value
			end
		end
		if #options.values > 0 then
			local activeRow, activeEntry = self.guideRow, self.guideEntry
			if picker.BFL_ComparisonRow ~= activeRow or picker.BFL_ComparisonEntry ~= activeEntry or picker.BFL_ComparisonCurrent ~= current then
				picker.BFL_ComparisonRow, picker.BFL_ComparisonEntry, picker.BFL_ComparisonCurrent = activeRow, activeEntry, current
				BFL.InitializeDropdown(picker, options, function(value)
					return value == picker.BFL_ComparisonSelection
				end, function(value)
					if self.guideRow ~= activeRow or self.guideEntry ~= activeEntry then return end
					self.comparisonValue = value
					self:QueueComparison()
				end, 240)
			end
			BFL.SetDropdownWidth(picker, pickerWidth)
			picker:ClearAllPoints()
			picker:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -bottom)
			picker:Show()
			BFL.SetDropdownText(picker, ValueText(alternate))
			bottom = bottom + picker:GetHeight() + 8
		else
			picker:Hide()
		end
	elseif picker then
		picker:Hide()
	end
	if not binary then
		bottom = self:LayoutComparisonEditor(control, guide, alternate, width, bottom)
	elseif self.comparisonEditor then
		local editor = self.comparisonEditor
		self.comparisonEditor = nil
		editor:Hide()
	end

	local key = guide[1]
	local pairBrokerExcerpts = guide.brokerTooltip
		and key ~= "brokerShowHints" and key ~= "guildBrokerShowHints"
		and key ~= "brokerTooltipMode" and key ~= "guildBrokerFilter"
	local minimumPairWidth = pairBrokerExcerpts and 374 or 490
	local stack = width < minimumPairWidth or guide.header or guide.social
		or (guide.brokerTooltip and not pairBrokerExcerpts) or guide.theme or guide.geometry or guide.windowFont or guide.privacy or guide.filterEditor
	local laneWidth = stack and width or math.floor((width - 10) / 2)
	top = bottom
	for index, value in ipairs({ current, alternate }) do
		local lane = self:ComparisonLane(index, content)
		lane:ClearAllPoints()
		lane:SetPoint("TOPLEFT", content, "TOPLEFT", stack and 0 or (index - 1) * (laneWidth + 10), -(stack and bottom or top))
		lane:SetWidth(laneWidth)
		lane:Show()
		lane.title:SetWidth(laneWidth)
		local title = Text(binary and (index == 1 and "STATUS_DISABLED" or "STATUS_ENABLED")
			or (index == 1 and "SETTINGS_COMPARE_CURRENT" or "SETTINGS_COMPARE_ALTERNATE"))
		local label = not binary and ValueText(value)
		if guide.windowFont and value == 0 then label = DEFAULT end
		if binary then title = title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
		lane.title:SetText(label and label ~= "" and (title .. " · " .. label) or title)
		local height = self:RenderComparisonLane(lane, guide, db, value, laneWidth, lane.title:GetStringHeight() + 5)
		lane:SetHeight(height)
		DisableSampleMouse(lane)
		bottom = stack and bottom + height or math.max(bottom, top + height)
	end

	return bottom
end

function Review:UpdateComparisonHighlight()
	local guide = self.guideEntry and self.guideEntry[4]
	local marker = self.favoriteHighlight
	local widget
	if guide and self.markComparison and not (guide.header or guide.social or guide.theme
		or guide.geometry or guide.privacy or guide.outcome or guide.tagGroups or guide.groupOrder or guide.groupEditorName
		or guide.brokerTooltip or guide.brokerLine)
	then
		for _, candidate in ipairs(self.sampleWidgets) do
			local data = candidate.BFL_SettingsSampleData
			if candidate:IsVisible() and data then
				if (guide.selfExample and data.selfExample) or (guide.group and (guide.group == true and data.groupId or guide.group == data.groupId))
					or (not guide.selfExample and not guide.group and data.uid == "bfl_settings_example_" .. (guide.friend or 1)) then
					widget = candidate
					break
				end
			end
		end
	end
	if not widget and guide and self.markComparison and self.brokerSample then
		if guide.brokerLine then widget = self.brokerSample.display end
		if guide.brokerTooltip then widget = self.brokerSample.surface end
	end
	if not widget and guide and self.markComparison and guide.header and self.headerSample then
		local scene = self.headerSample
		local region = scene[guide.region]
		widget = region and region:IsVisible() and region or scene
	end
	if not widget and guide and self.markComparison and guide.social then
		local scene = self.preview.socialSamples and self.preview.socialSamples[guide.social]
		if scene and scene:IsVisible() then
			local tabID = guide.tab or guide[1] == "friendTabOrder" and guide.identity
			if tabID then
				for _, rail in ipairs(scene.rails) do
					local tab = rail.tabs[tabID]
					if tab and tab:IsVisible() then widget = tab; break end
				end
			elseif guide[1] == "modernSideTabPosition" then
				widget = scene.rails and scene.rails[1]
			else
				local row = scene.rows[1]
				widget = scene.group or (row and guide.region and row[guide.region]) or scene.actionHint or row
			end
		end
	end
	if not widget then
		if marker then marker:Hide() end
		return
	end
	if not marker then
		marker = CreateFrame("Frame", nil, self.preview, "BackdropTemplate")
		marker.selection = marker:CreateTexture(nil, "BACKGROUND")
		marker.selection:SetAllPoints()
		marker:EnableMouse(false)
		self.favoriteHighlight = marker
	end
	local widgetFrame = widget.GetFrameLevel and widget or widget:GetParent()
	marker:SetParent(widgetFrame:GetParent())
	local field = guide[2]
	local region = field and widget[field]
	marker:ClearAllPoints()
	if field == "gameAccountBadge" and widget.gameIcon then
		-- The badge is overlaid on the game icon and extends beyond its bottom right.
		marker:SetPoint("TOPLEFT", widget.gameIcon, "TOPLEFT", -3, 3)
		marker:SetPoint("BOTTOMRIGHT", widget.gameIcon, "BOTTOMRIGHT", 7, -7)
	elseif region and region:IsShown() and region:GetWidth() > 0 then
		marker:SetPoint("TOPLEFT", region, "TOPLEFT", -2, 2)
		marker:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", 2, -2)
	elseif field == "favoriteIcon" then
		local lane = self.comparisonLanes and self.comparisonLanes[2]
		local example = lane and lane.widgets[1] and lane.widgets[1].favoriteIcon
		local _, _, relativePoint, x, y
		if example and example:IsShown() then _, _, relativePoint, x, y = example:GetPoint(1) end
		if not (relativePoint and widget.Name) then marker:Hide(); return end
		local width, height = example:GetSize()
		marker:SetPoint("TOPLEFT", widget.Name, relativePoint, math.min(x, math.max(0, widget.Name:GetWidth() - width)) - 3, y + 3)
		marker:SetSize(width + 6, height + 6)
	else
		marker:SetPoint("TOPLEFT", widget)
		marker:SetPoint("BOTTOMRIGHT", widget)
	end
	marker:SetFrameLevel(widgetFrame:GetFrameLevel() + 1)
	local modern = self:ApplyModernSettingSelection(marker.selection)
	marker.selection:SetShown(modern)
	if marker.modern ~= modern then
		marker.modern = modern
		if modern then
			marker:SetBackdrop(nil)
		else
			marker:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
			marker:SetBackdropColor(1, 0.82, 0.3, 0.12)
			marker:SetBackdropBorderColor(1, 0.82, 0.3, 0.9)
		end
	end
	marker:Show()
end

function Review:SetFavoriteHovered(hovered)
	if self.favoriteHovered == hovered then return end
	self.favoriteHovered = hovered
	if self.sample == "friends" and self.sampleNext:IsShown() then self:QueueSample() end
end

function Review:UpdateSettingHelpPinButton()
	local button = self.hoverHelp.pinButton
	button:SetText(Text(self.pinnedGuideID and "SETTINGS_GUIDE_UNPIN" or "SETTINGS_GUIDE_PIN"))
	button:SetWidth(button.label:GetStringWidth() + 8)
	button:SetShown(self.guideEntry ~= nil)
end

function Review:RenderFormatFields(width, top)
	local guide = self.guideEntry and self.guideEntry[4]
	local panel = self.formatFieldsPanel
	if not (guide and guide.formatFields) then
		if panel then panel:Hide() end
		return top
	end
	if not panel then
		panel = CreateFrame("Frame", nil, self.hoverHelp.content)
		self.formatFieldsPanel = panel
		panel.rows = {}
		panel.header = TextLink(panel, Text("SETTINGS_FORMAT_FIELDS"), function()
			self.formatFieldsExpanded = not self.formatFieldsExpanded
			self:LayoutSettingHelp()
			if self.previewDetached then
				self.hoverHelp.scroll:SetVerticalScroll(self.formatFieldsExpanded and panel.top or 0)
			end
		end)
		panel.header.chevron = ReviewIcon(panel.header, "chevron-right", 14)
		panel.header.chevron:SetPoint("LEFT")
		panel.header.chevron:SetVertexColor(0.92, 0.76, 0.45)
		panel.header.label:SetPoint("LEFT", 19, 0)
		panel.hint = Label(panel, "BetterFriendlistFontHighlightSmall", Text("SETTINGS_FORMAT_FIELDS_COPY_HINT"))
	end
	panel:ClearAllPoints()
	panel:SetPoint("TOPLEFT", 0, -top)
	panel.top = top
	panel:SetWidth(width)
	panel:Show()
	panel.header:SetPoint("TOPLEFT")
	panel.header:SetWidth(width)
	local expanded = self.formatFieldsExpanded == true
	panel.header.chevron:SetRotation(expanded and -math.pi / 2 or 0)
	panel.hint:SetShown(expanded)
	local y = 28
	if expanded then
		panel.hint:SetPoint("TOPLEFT", 0, -y)
		panel.hint:SetWidth(width)
		y = y + panel.hint:GetStringHeight() + 8
	end
	local fields = self.settings:GetFormatFields(guide.formatFields == "toast" and "toast" or guide.formatFields == "info")
	for index, field in ipairs(fields) do
		local row = panel.rows[index]
		if not row then
			row = CreateFrame("Frame", nil, panel)
			panel.rows[index] = row
			row.token = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
			row.token:SetAutoFocus(false)
			row.token:SetFontObject("BetterFriendlistFontHighlightSmall")
			row.token:SetTextInsets(4, 4, 0, 0)
			row.token:SetJustifyH("LEFT")
			row.token:SetScript("OnEditFocusGained", function(box) box:HighlightText() end)
			row.token:SetScript("OnMouseUp", function(box) box:HighlightText() end)
			row.token:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
			row.token:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
			row.token:SetScript("OnTextChanged", function(box)
				if box.BFL_FormatToken and box:GetText() ~= box.BFL_FormatToken then
					box:SetText(box.BFL_FormatToken)
					box:HighlightText()
				end
			end)
			row.description = Label(row, "BetterFriendlistFontHighlightSmall", "")
			row.token:SetPoint("TOPLEFT", 5, 0)
			row.token:SetSize(115, 24)
			row.description:SetPoint("TOPLEFT", row.token, "TOPRIGHT", 12, -4)
		end
		row:SetShown(expanded)
		if expanded then
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -y)
			row:SetWidth(width)
			row.token.BFL_FormatToken = field.token
			row.token:SetText(field.token)
			row.description:SetWidth(math.max(1, width - 132))
			row.description:SetText(field.description)
			row:SetHeight(math.max(28, row.description:GetStringHeight() + 8))
			BFL:GetModule("LegacySettingsStyle"):SkinActions(nil, row.token)
			y = y + row:GetHeight()
		else
			row.token:ClearFocus()
		end
	end
	for index = #fields + 1, #panel.rows do panel.rows[index]:Hide() end
	panel:SetHeight(y)
	return top + y + 12
end

function Review:LayoutSettingHelp()
	local help = self.hoverHelp
	if not self.helpVisible then
		help:Hide()
		return
	end
	if not self.previewDetached then
		local available = (help:GetTop() or 0) - (self.support:GetTop() or 0) - 6
		help:SetHeight(math.max(68, available))
	end
	self:UpdateSettingHelpPinButton()
	if self.pinnedGuideID then self:UpdatePinnedSettingHighlight() end
	local width = math.max(1, help:GetWidth() - 34)
	local entries = self.guideEntries or { { nil, Text("SETTINGS_GUIDE_PROMPT") } }
	local y = 1
	for index, entry in ipairs(entries) do
		local card = help.sections[index]
		if not card then
			card = {
				title = Label(help.content, "BetterFriendlistFontNormal", ""),
				body = Label(help.content, "BetterFriendlistFontHighlight", ""),
			}
			help.sections[index] = card
		end
		card.title:SetText(entry[1] or "")
		card.title:SetWidth(width)
		card.title:SetPoint("TOPLEFT", 0, -y)
		card.title:SetShown(entry[1] ~= nil)
		if entry[1] then y = y + card.title:GetStringHeight() + 7 end
		card.body:SetText(entry[2])
		card.body:SetWidth(width)
		card.body:SetPoint("TOPLEFT", 0, -y)
		card.body:Show()
		y = y + card.body:GetStringHeight() + 17
	end
	for index = #entries + 1, #help.sections do
		help.sections[index].title:Hide()
		help.sections[index].body:Hide()
	end
	y = self:RenderFormatFields(width, y)
	y = self:RenderSettingComparison(width, y)
	self:UpdateComparisonHighlight()
	local style = BFL:GetModule("LegacySettingsStyle")
	if self.guideEntry and self.guideEntry.showComparison and style then
		style:SkinComparison(self)
		self:KeepSamplesPassive()
	end
	help.scroll.BFL_SettingsContentHeight = y
	help.content:SetSize(width, y)
	help.scroll:UpdateScrollChildRect()
	self.settings:UpdateLegacySettingsScrollbar(help.scroll)
	local dock = BFL:GetModule("SettingsPreviewDock")
	if dock then dock:RefreshSkinLevels() end
	help:Show()
end

function Review:ShowSettingHelp(row, slot, highlightPreview)
	if self.helpTooltips then return end
	if self.pinnedGuideID then return end
	local entry = row.BFL_SettingGuide and row.BFL_SettingGuide[slot or 1]
	if not entry then return end
	self.markComparison = highlightPreview ~= false
	if self.guideRow ~= row or self.guideEntry ~= entry then
		local variantChanged = SampleVariant(self.guideEntry) ~= SampleVariant(entry)
		self.guideRow, self.guideEntry = row, entry
		self.guideEntries = { entry }
		self.comparisonValue = nil
		if variantChanged then self:QueueSample() end
		self:SetFavoriteHovered(self.route == "rows" and IsFavoriteGuide(self.guideEntries))
		self:LayoutSettingHelp()
		local fields = self.formatFieldsPanel
		local showFields = self.previewDetached and entry[4] and entry[4].formatFields and self.formatFieldsExpanded == true
		self.hoverHelp.scroll:SetVerticalScroll(showFields and fields and fields.top or 0)
	else
		self:UpdateComparisonHighlight()
	end
end

function Review:ToggleSettingHelpPin(row, slot)
	local entry = row and row.BFL_SettingGuide and row.BFL_SettingGuide[slot]
	if not entry then return end
	local wasPinned = self.pinnedGuideID and self.guideRow == row and self.guideEntry == entry
	self.pinnedGuideID = nil
	if not wasPinned then
		self:ClearFocus()
		self:ShowSettingHelp(row, slot, self.route ~= "friendTabs")
		self.pinnedGuideID = entry[5]
		self:UpdatePinnedSettingHighlight()
	elseif self.hoverTint then
		self.hoverTint:Hide()
	end
	self:UpdateSettingHelpPinButton()
end

function Review:FindGuideRow(owner)
	while not BFL:IsSecret(owner) and owner and owner ~= self.scroll do
		if (owner.IsForbidden and owner:IsForbidden()) or not owner.GetParent then return end
		if self.guideRowsByFrame[owner] then return owner end
		owner = owner:GetParent()
	end
end

function Review:GetHoveredGuideRow(forPin)
	if not (self.active and (self.helpTooltips or self.hoverHelp:IsVisible()) and BFL:IsRegionMouseOver(self.scroll)) then return end
	-- A control inside a row can own mouse focus. Walk to the row before
	-- falling back to its hit rectangle for the label and the empty space.
	local focus
	if GetMouseFoci then
		local foci = GetMouseFoci()
		if foci and not BFL:IsSecret(foci) and not (issecrettable and issecrettable(foci)) then focus = foci[1] end
	elseif GetMouseFocus then
		focus = GetMouseFocus()
	end
	local row = self:FindGuideRow(focus)
	-- The row label and background pin the help. Let its controls own their clicks.
	if forPin and row and (focus ~= row or not row.GetScript or row:GetScript("OnMouseDown") or row:GetScript("OnMouseUp")
		or (row:IsObjectType("Button") and row:GetScript("OnClick"))) then return end
	if not row then
		if BFL:IsSecret(focus) then return end
		local overBackground = not focus or focus == UIParent or focus == self.frame or focus == self.frame.MainInset
		while not BFL:IsSecret(focus) and focus and focus ~= self.scroll and not overBackground do
			if (focus.IsForbidden and focus:IsForbidden()) or not focus.GetParent then return end
			focus = focus:GetParent()
		end
		if not overBackground and (BFL:IsSecret(focus) or focus ~= self.scroll) then return end
		for _, candidate in ipairs(self.guideRows) do
			if candidate:IsVisible() and BFL:IsRegionMouseOver(candidate) then
				row = candidate
				break
			end
		end
	end
	if row and row:IsVisible() then return row end
end

function Review:GetGuideSlot(row)
	local count = row.BFL_SettingSlotCount or 1
	if count == 1 then return 1 end
	if row.BFL_StackedChecks then
		local _, y = GetCursorPosition()
		return y / row:GetEffectiveScale() >= (row:GetTop() or 0) - row:GetHeight() / 2 and 1 or 2
	end
	if row.BFL_SettingSlotRects then
		for slot, rect in ipairs(row.BFL_SettingSlotRects) do
			if BFL:IsRegionMouseOver(rect) then return slot end
		end
		if row.BFL_SettingsExactSlots then return end
	end
	local left = row:GetLeft()
	if not left then return 1 end
	local x = GetCursorPosition() / row:GetEffectiveScale() - left
	for slot = 1, count - 1 do
		if x < self:GetGuideBoundary(row, slot, count) then return slot end
	end
	return count
end

function Review:GetGuideBoundary(row, slot, count)
	if slot == 0 then return -6 end
	if slot == count then return row:GetWidth() + 6 end
	local labels = row.BFL_SettingGridLabels
	if labels and row.LeftCheckbox and labels[2] then
		local left, checkRight, labelLeft = row:GetLeft(), row.LeftCheckbox:GetRight(), labels[2]:GetLeft()
		if left and checkRight and labelLeft then return (checkRight + labelLeft) / 2 - left end
	end
	local controls = row.BFL_SettingSlotControls
	if controls and controls[slot] and controls[slot + 1] then
		local left, first, second = row:GetLeft(), controls[slot]:GetRight(), controls[slot + 1]:GetLeft()
		if left and first and second then return (first + second) / 2 - left end
	end
	return row:GetWidth() * slot / count
end

function Review:IsHelpInteractionLocked(ignoreMouseDown)
	local activeInput = self.guideRow and self.guideRow.Input
	local comparisonInput = self.comparisonEditor and self.comparisonEditor.Input
	local iconPicker = BetterFriendlistIconSelectorFrame
	return BFL.BrokerUtils.IsMenuOpen() or iconPicker and iconPicker:IsShown()
		or comparisonInput and comparisonInput:IsVisible() and comparisonInput:HasFocus()
		or activeInput and activeInput:HasFocus()
		or not ignoreMouseDown and self.guideRow and IsMouseButtonDown and IsMouseButtonDown("LeftButton")
		or ColorPickerFrame and ColorPickerFrame:IsShown()
end

function Review:HandleSettingHelpClick(event, button)
	if button ~= "LeftButton" or not (self.active and self.guideRowsByFrame and self.hoverHelp:IsVisible()) then return end
	local press = self.pinPress
	self.pinPress = nil
	if self:IsHelpInteractionLocked(true) then return end
	local row = self:GetHoveredGuideRow(true)
	local slot = row and self:GetGuideSlot(row)
	local entry = slot and row.BFL_SettingGuide[slot]
	if not entry then return end
	local x, y = GetCursorPosition()
	if event == "GLOBAL_MOUSE_DOWN" then
		self.pinPress = { row = row, slot = slot, x = x, y = y }
	elseif press and press.row == row and press.slot == slot and math.abs(x - press.x) <= 6 and math.abs(y - press.y) <= 6 then
		self:ToggleSettingHelpPin(row, slot)
	end
end

function Review:HideSettingTooltip()
	if self.tooltipGuideRow and BFL_Tooltip:GetOwner() == self.tooltipGuideRow then BFL_Tooltip:Hide() end
	self.tooltipGuideRow, self.tooltipGuideEntry = nil, nil
end

function Review:ShouldHighlightSettingHover(row)
	-- The sortable tab list keeps its own visibility/order hit targets.
	return not row.BFL_SuppressSettingHover and (self.route ~= "friendTabs" or not row.BFL_SettingsExactSlots)
end

function Review:UpdateSettingTooltip()
	local row = not self:IsHelpInteractionLocked() and self:GetHoveredGuideRow()
	local slot = row and self:GetGuideSlot(row)
	local entry = slot and row.BFL_SettingGuide[slot]
	if not entry then
		self:HideSettingTooltip()
		if self.hoverTint then self.hoverTint:Hide() end
		return
	end
	if self.tooltipGuideRow ~= row or self.tooltipGuideEntry ~= entry or not BFL_Tooltip:IsShown()
		or BFL_Tooltip:GetOwner() ~= row then
		self.tooltipGuideRow, self.tooltipGuideEntry = row, entry
		BFL_Tooltip:SetOwner(row, "ANCHOR_RIGHT")
		BFL_Tooltip:SetText(entry[1])
		BFL_Tooltip:AddLine(entry[2], 1, 1, 1, true)
		BFL_Tooltip:Show()
		local backing = BFL_Tooltip.BFL_DarkBackdrop
		if backing then backing:SetFrameLevel(math.max(0, BFL_Tooltip:GetFrameLevel() - 1)) end
	end
	if self:ShouldHighlightSettingHover(row) then
		self:ShowSettingHelpHighlight(row, slot)
	elseif self.hoverTint then
		self.hoverTint:Hide()
	end
end

function Review:UpdateSettingHelpHover()
	local dock = BFL:GetModule("SettingsPreviewDock")
	if dock and dock.resizing then return end
	if self.helpTooltips then self:UpdateSettingTooltip(); return end
	if self.pinnedGuideID or not self.guideRowsByFrame then return end
	local locked = self:IsHelpInteractionLocked()
	local row = not locked and self:GetHoveredGuideRow()
	local tint = self.hoverTint
	if not row then
		if tint then tint:Hide() end
		if not locked and not BFL:IsRegionMouseOver(self.hoverHelp) and not self.focusedRow then
			self.markComparison = false
			self:SetFavoriteHovered(false)
			self:UpdateComparisonHighlight()
		end
		return
	end
	local slot = self:GetGuideSlot(row)
	if not slot then
		if tint then tint:Hide() end
		return
	end
	local highlight = self:ShouldHighlightSettingHover(row)
	self:ShowSettingHelp(row, slot, highlight)
	if not highlight or self.focusedRow == row or not row.BFL_SettingGuide[slot] then
		if tint then tint:Hide() end
		return
	end
	self:ShowSettingHelpHighlight(row, slot)
end

function Review:UpdatePinnedSettingHighlight()
	local row = self.guideRow
	for slot, entry in pairs(row and row.BFL_SettingGuide or {}) do
		if entry == self.guideEntry then
			self:ShowSettingHelpHighlight(row, slot, true)
			return
		end
	end
	if self.hoverTint then self.hoverTint:Hide() end
end

function Review:ShowSettingHelpHighlight(row, slot, pinned)
	local tint = self.hoverTint
	if not tint then
		tint = CreateFrame("Frame", nil, self.content)
		tint:EnableMouse(false)
		local fill = tint:CreateTexture(nil, "BACKGROUND")
		fill:SetAllPoints()
		tint.fill = fill
		self.hoverTint = tint
	end
	if not self:ApplyModernSettingSelection(tint.fill, pinned and 0.75 or 0.45) then
		local r, g, b = BFL:GetThemeAccentColor(1, 0.82, 0.30)
		tint.fill:SetBlendMode("BLEND")
		tint.fill:SetVertexColor(1, 1, 1, 1)
		tint.fill:SetColorTexture(r, g, b, pinned and 0.16 or 0.08)
	end
	tint:ClearAllPoints()
	local count = row.BFL_SettingSlotCount or 1
	local rect = row.BFL_SettingSlotRects and row.BFL_SettingSlotRects[slot]
	local label = row.BFL_SettingGridLabels and row.BFL_SettingGridLabels[slot]
	local check = label and (slot == 1 and row.LeftCheckbox or row.RightCheckbox)
	if rect then
		tint:SetPoint("TOPLEFT", rect, "TOPLEFT", -3, 2)
		tint:SetPoint("BOTTOMRIGHT", rect, "BOTTOMRIGHT", 3, -2)
	elseif check then
		local checkInset = check.BFL_SettingsCheckboxBorderInset or 0
		local half = row:GetHeight() / (row.BFL_StackedChecks and 4 or 2)
		tint:SetPoint("TOPLEFT", label, "LEFT", -6, half + 2)
		tint:SetPoint("BOTTOMRIGHT", check, "RIGHT", 4 - checkInset, -half - 2)
	else
		tint:SetPoint("TOPLEFT", row, "TOPLEFT", self:GetGuideBoundary(row, slot - 1, count), 2)
		tint:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", self:GetGuideBoundary(row, slot, count) - row:GetWidth(), -2)
	end
	tint:SetFrameLevel(row:GetFrameLevel())
	tint:Show()
end

local function GetGuideDescription(key)
	if not key then return end
	return OptionalText(Catalog.guideDescriptions[key])
		or OptionalText(key .. "_DESC")
		or OptionalText(key .. "_TOOLTIP_DESC")
		or OptionalText(key .. "_TOOLTIP")
end

function Review:BindSettingHelp(row, guideKeys, section)
	-- Static labels are FontStrings, including on clients that expose HookScript
	-- on those regions. Only interactive frame rows participate in hover help.
	if not row:IsObjectType("Frame") or row.BFL_SettingsSectionHeader then return end
	row.BFL_SettingGuide = nil
	local labels = row.BFL_SearchLabels
		or { row.GetText and row:GetText() or row.nameText and row.nameText:GetText() }
	local slotCount = row.BFL_SettingSlotCount or 1
	local sectionContext = OptionalText(Catalog.guideSectionContext[section])
	if Catalog.guideFontSections[section] then
		sectionContext = Text("SETTINGS_GUIDE_FONT_SCOPE"):format(Text(section))
	end
	local pageContext = OptionalText(Catalog.guidePageContext[self.route])
	local entries = {}
	for slot = 1, slotCount do
		local label = labels[slot]
		if type(label) == "string" and label ~= "" then
			local key = row.BFL_SettingHelpKey or guideKeys[Normalize(label)]
			if slotCount == 1 and not key then
				for alias = 2, #labels do
					key = guideKeys[Normalize(labels[alias])]
					if key then break end
				end
			end
			local comparison = row.BFL_Comparison and row.BFL_Comparison[slot]
			local guide = comparison and comparison.help or key and Catalog.guides[key]
			local description = guide and Text(guide) or row.BFL_SettingDescriptions and row.BFL_SettingDescriptions[slot]
			if comparison and comparison.purpose then
				description = comparison.purpose .. (description and ("\n\n" .. description) or "")
			end
			if not description or Normalize(description) == Normalize(label) then
				description = GetGuideDescription(key)
			end
			if description and Normalize(description) == Normalize(label) then description = nil end
			if not description then
				description = sectionContext or pageContext
			elseif not guide and sectionContext and description ~= sectionContext then
				description = description .. "\n\n" .. sectionContext
			end
			local choices = row.BFL_SettingChoices
			if not guide and key ~= "SETTINGS_FONT_FLAGS" and choices and #choices >= 2 and #choices <= 6 then
				local alternatives = Text("SETTINGS_GUIDE_CHOICES"):format(table.concat(choices, " · "))
				description = description and (description .. "\n\n" .. alternatives) or alternatives
			end
			-- A setting row keeps its hover/pin target even without bespoke help.
			description = description or ""
			if description then
				local routeComparisons = Catalog.comparisons[self.route]
				local sectionComparisons = routeComparisons and routeComparisons[section]
				comparison = comparison or routeComparisons and (routeComparisons[key] or sectionComparisons and sectionComparisons[key])
				if comparison and (slot == 1 and row.LeftCheckbox or slot == 2 and row.RightCheckbox) then
					comparison = setmetatable({ binary = true }, { __index = comparison })
				end
				local exactID = row.BFL_SettingIdentities and row.BFL_SettingIdentities[slot]
				local stableKey = exactID or comparison and comparison.identity or row.BFL_SettingIdentity or key or Normalize(label)
				local id = table.concat({ self.route, section or "", stableKey, exactID and "control" or slot }, "/")
				entries[slot] = {
					label, description, key, comparison, id,
					showComparison = Catalog.ShowIndividualPreview(self.route, section, key, comparison),
				}
			end
		end
	end
	if not next(entries) then return end
	row.BFL_SettingGuide = entries
	for slot, entry in pairs(entries) do
		local control = entry[4] and entry[4].control
		local input = control and control.Input
		if input and not input.BFL_ComparisonFocusBound then
			input.BFL_ComparisonFocusBound = true
			input:HookScript("OnEditFocusGained", function()
				if self.active and self.guideRowsByFrame and self.guideRowsByFrame[row] then self:ShowSettingHelp(row, slot) end
			end)
		end
	end
	if row.Input and not row.BFL_ComparisonFocusBound then
		row.BFL_ComparisonFocusBound = true
		row.Input:HookScript("OnEditFocusGained", function()
			if self.active and self.guideRowsByFrame and self.guideRowsByFrame[row] then self:ShowSettingHelp(row) end
		end)
	end
	local flags = BFL:GetModule("SettingsNewFlags")
	if flags then flags:BindRow(self, row, section) end
end

function Review:OnBuilt(tab)
	local route = self.route
	local page = route and Catalog.pages[route]
	if not page or tab ~= self.content[Catalog.tabs[page[1]]] then
		return
	end
	if self.focused then
		self:ClearFocus()
	end

	local main, details = {}, {}
	local section
	self.controlRows = {}
	self.controlSections = {}
	self.sectionRows = {}
	self.anchorRows = {}
	local guideKeys = {}
	for _, keys in pairs(Catalog.search[route] or {}) do
		for _, key in ipairs(keys) do
			guideKeys[Normalize(Text(key))] = key
		end
	end
	for _, row in ipairs(tab.components or {}) do
		section = row.BFL_LegacySectionKey or section
		local destination = row.BFL_LegacyRoute or Catalog.sections[section] or Catalog.tabRoutes[page[1]]
		if row.BFL_LegacyAvailable == nil then
			row.BFL_LegacyAvailable = row:IsShown()
		end
		if destination == route then
			local isDetail = Catalog.details[section]
			local rows = isDetail and details or main
			rows[#rows + 1] = row
			row:SetShown(row.BFL_LegacyAvailable and (not isDetail or self.detailsOpen))
			if row.BFL_LegacySectionKey then
				self.sectionRows[section] = row
			end
			if row.BFL_LegacyAnchor then
				self.anchorRows[row.BFL_LegacyAnchor] = row
			end
			self.controlRows[#self.controlRows + 1] = row
			self.controlSections[row] = section
			self:BindSettingHelp(row, guideKeys, section)
			for _, child in ipairs(row.BFL_ReviewChildren or {}) do
				self.controlRows[#self.controlRows + 1] = child
				self.controlSections[child] = section
				self:BindSettingHelp(child, guideKeys, section)
			end
		else
			row:Hide()
		end
	end

	for _, header in pairs(self.friendSectionRows or {}) do
		header:Hide()
	end
	if route == "rows" then
		main = self:ArrangeFriendControls(tab, main)
	elseif route == "notifications" then
		main = self:ArrangeToastControls(tab, main)
	end

	if route == "help" then
		for _, button in ipairs(self.helpButtons) do
			button:SetParent(tab)
			PositionContentRow(button, tab)
			button:Show()
			self:BindSettingHelp(button, guideKeys)
			table.insert(main, 1, button)
		end
	end
	if #details > 0 then
		self.detailsButton:SetParent(tab)
		PositionContentRow(self.detailsButton, tab)
		local detailSection = details[1].BFL_LegacySectionKey
		for _, row in ipairs(details) do
			if row.BFL_LegacySectionKey and row.BFL_LegacySectionKey ~= detailSection then
				detailSection = nil
				break
			end
		end
		self.detailsButton.label:SetText(Text(detailSection or "SETTINGS_LEGACY_MORE"))
		self.detailsButton.chevron:SetRotation(self.detailsOpen and -math.pi / 2 or 0)
		self.detailsButton:Show()
		main[#main + 1] = self.detailsButton
		if self.detailsOpen then
			for _, row in ipairs(details) do
				main[#main + 1] = row
			end
		end
	else
		self.detailsButton:Hide()
	end
	self:LayoutControls(tab, main)
end

function Review:LayoutControls(tab, main)
	local shown = {}
	self.guideRows = {}
	self.guideRowsByFrame = {}
	for _, row in ipairs(main) do
		if row:IsShown() then
			shown[#shown + 1] = row
			if row.BFL_SettingGuide then
				self.guideRows[#self.guideRows + 1] = row
				self.guideRowsByFrame[row] = true
			end
			for _, child in ipairs(row.BFL_ReviewChildren or {}) do
				if child.BFL_SettingGuide then
					self.guideRows[#self.guideRows + 1] = child
					self.guideRowsByFrame[child] = true
				end
			end
		end
	end
	if self.guideEntry then
		local activeID = self.guideEntry[5]
		local resolved
		for _, row in ipairs(self.guideRows) do
			for _, entry in pairs(row.BFL_SettingGuide) do
				if row:IsShown() and entry[5] == activeID then
					self.guideRow, self.guideEntry, self.guideEntries = row, entry, { entry }
					resolved = true
					break
				end
			end
			if resolved then break end
		end
		if not resolved then
			self.guideRow, self.guideEntry, self.guideEntries, self.comparisonValue = nil, nil, nil, nil
			self.pinnedGuideID = nil
			if self.hoverTint then self.hoverTint:Hide() end
			self:SetFavoriteHovered(false)
		end
	end
	self.stackedRows = shown
	self.controlsHeight = Stack(shown, tab)
	local style = BFL:GetModule("LegacySettingsStyle")
	if style then style:OnSectionsLaidOut(shown) end
	self:Layout()
	local flags = BFL:GetModule("SettingsNewFlags")
	if flags and self.route == "table" then
		-- Selecting another column also changes the navigation badge.
		flags:RefreshNavigation(self)
	elseif flags then
		flags:RefreshPageAction(self)
	end
	if not self.guideEntry then
		for _, row in ipairs(self.guideRows) do
			if row.Input and row.Input:HasFocus() then
				self:ShowSettingHelp(row)
				break
			end
		end
	end
end

local function IsHiddenPage(reason)
	return reason == "client" or reason == "beta"
end

function Review:RefreshNavigationSkin()
	for _, row in ipairs(self.visibleNavRows or {}) do
		LayoutNavigationSelection(row)
	end
end

function Review:UpdateNavigation(category)
	local pages = {}
	for index = 3, #category do
		local route = category[index]
		local _, reason = self.settings:GetLegacyTabAvailability(Catalog.pages[route][1])
		if not IsHiddenPage(reason) and IsRouteVisible(route) then
			pages[#pages + 1] = route
		end
	end

	local expanded = #pages > 1
	local visible = self.visibleNavRows
	wipe(visible)
	for _, row in ipairs(self.subButtons) do
		row:Hide()
	end
	for index, row in ipairs(self.navButtons) do
		local current = Catalog.categories[index] == category and not self.searchActive
		SelectNavigationRow(row, current and not expanded, current and expanded)
		visible[#visible + 1] = row
		if current and expanded then
			for pageIndex, route in ipairs(pages) do
				local subRow = self.subButtons[pageIndex]
				subRow.route = route
				subRow.label:SetText(Text(Catalog.pages[route][2]))
				SelectNavigationRow(subRow, route == self.route)
				subRow:Show()
				visible[#visible + 1] = subRow
			end
		end
	end
	local flags = BFL:GetModule("SettingsNewFlags")
	if flags then flags:RefreshNavigation(self) end
end

function Review:UpdateAvailability()
	if not self.active then return end
	if self.searchActive then
		self:ShowResults(self.search:GetText())
	elseif self.route then
		local _, reason = self.settings:GetLegacyTabAvailability(Catalog.pages[self.route][1])
		if reason == "client" or not IsRouteVisible(self.route) then
			self:ShowHome()
		elseif reason == "beta" then
			self:Navigate(self.route)
		else
			self:UpdateNavigation(GetRouteCategory(self.route))
			self:Layout()
		end
	end
end

function Review:ShowPageFrame()
	HideTabFrames(self.content)
	self.settings:ClearFilterSortPreview(true)
	self.settings:HideFilterSortEditorPanel()
	self.pageFrame:Show()
	self.message:Show()
	if self.home then
		self.home:Hide()
		self.home.release:Hide()
	end
	self.listHeight = 37
	for _, button in ipairs(self.listButtons) do
		button.settingHit = nil
		button:Hide()
	end
end

local categoryIcons = {
	friends = "user", groups = "users", appearance = "layers", social = "users",
	privacy = "shield", data = "database", help = "help-circle",
}

function Review:ListButton(index, text, action, path, route)
	local row = self.listButtons[index]
	if not row then
		row = NavigationRow(self.pageFrame, text, action, 8)
		row.chevron = ReviewIcon(row, "chevron-right", 16)
		row.chevron:SetPoint("RIGHT", -10, 0)
		row.chevron:SetVertexColor(0.92, 0.76, 0.45)
		row.icon = ReviewIcon(row, "settings", 20)
		row.icon:SetPoint("LEFT", 11, 0)
		row.icon:SetVertexColor(1, 0.82, 0.3)
		row.path = Label(row, "BetterFriendlistFontDisableSmall", "")
		row.path:SetPoint("TOPLEFT", 42, -26)
		row.path:SetPoint("TOPRIGHT", -36, -26)
		row.path:SetHeight(16)
		row.path:SetWordWrap(false)
		row.divider = row:CreateTexture(nil, "BACKGROUND")
		row.divider:SetPoint("BOTTOMLEFT")
		row.divider:SetPoint("BOTTOMRIGHT")
		row.divider:SetHeight(1)
		row.divider:SetColorTexture(1, 1, 1, 0.08)
		self.listButtons[index] = row
	end

	local label = row.label
	label:SetText(text)
	row:SetScript("OnClick", action)
	local category = route and GetRouteCategory(route)
	row.icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\" .. (category and categoryIcons[category[1]] or "settings"))
	label:SetHeight(path and 20 or 27)
	label:SetPoint("LEFT", 42, path and 8 or 0)
	label:SetPoint("RIGHT", -36, path and 8 or 0)
	row.path:SetText(path or "")
	row.path:SetShown(path ~= nil)
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", 8, -self.listHeight)
	row:SetPoint("TOPRIGHT", -8, -self.listHeight)
	local height = path and 45 or 35
	row:SetHeight(height)
	self.listHeight = self.listHeight + height
	row:Show()
	return row
end

function Review:ClearPage()
	self:HideSettingTooltip()
	if self.comparisonIconEntry then
		self.comparisonIconEntry = nil
		if BetterFriendlistIconSelectorFrame then BetterFriendlistIconSelectorFrame:Hide() end
	end
	self:ClearFocus()
	if self.hoverHelp then self.hoverHelp:Hide() end
	self.guideEntries = nil
	self.pinnedGuideID, self.pinPress = nil, nil
	self.favoriteHovered = false
	self.guideRow, self.guideEntry, self.comparisonValue, self.markComparison = nil, nil, nil, nil
	if self.hoverTint then self.hoverTint:Hide() end
	if self.comparisonTimer then
		self.comparisonTimer:Cancel()
		self.comparisonTimer = nil
	end
	if self.comparisonEditor then
		self.comparisonEditorUpdating = true
		self.comparisonEditor:Hide()
		self.comparisonEditorUpdating = false
		self.comparisonEditor = nil
	end
	if self.comparisonPicker then
		self.comparisonPicker.BFL_ComparisonRow, self.comparisonPicker.BFL_ComparisonEntry = nil, nil
		self.comparisonPicker:Hide()
	end
	for _, lane in ipairs(self.comparisonLanes or {}) do
		ReleaseComparisonTooltip(lane)
		lane:Hide()
		for _, widget in ipairs(lane.widgets) do
			widget:Hide()
			widget.elementData, widget.friendData = nil, nil
		end
		if lane.renderer then wipe(lane.renderer.displayNameCache) end
		BFL.LegacySettingsSocialSamples:Hide(lane)
	end
	self.guideRows = nil
	self.guideRowsByFrame = nil
	self:ReleaseSample()
	self.detailsButton:Hide()
	for _, header in pairs(self.friendSectionRows or {}) do
		header:Hide()
	end
	for _, header in pairs(self.toastHeaders or {}) do
		header:Hide()
		header.defaultFormat, header.frameRows = nil, nil
	end
	for _, button in ipairs(self.helpButtons) do
		button:Hide()
	end
	self.pageFrame:Hide()
	if self.home then self.home:Hide() end
	self.route = nil
	if self.readPageButton then self.readPageButton:Hide() end
	self.stackedRows = nil
	self.controlsHeight = nil
	self.sample = nil
	self.sampleGroupID = nil
	self.controlRows = {}
	self.controlSections = {}
	self.sectionRows = {}
	self.anchorRows = {}
end

function Review:ClearSearch()
	self.searchActive = false
	self.clearingSearch = true
	self.search:SetText("")
	self.search:ClearFocus()
	self.clearingSearch = nil
end

local homeTasks = {
	{ route = "rows", title = "SETTINGS_LEGACY_TASK_FRIENDS", desc = "SETTINGS_LEGACY_TASK_FRIENDS_DESC" },
	{ route = "automatic", title = "SETTINGS_LEGACY_TASK_GROUPS", desc = "SETTINGS_LEGACY_TASK_GROUPS_DESC" },
	{ route = "stream", title = "SETTINGS_LEGACY_TASK_STREAM", desc = "SETTINGS_LEGACY_TASK_STREAM_DESC" },
}

local function CreateTaskCardBorder(card)
	local pieces = {}
	-- Sample the corners and straight runs from the same outline, so their
	-- stroke profile and pixel rounding agree where the pieces meet.
	local near, far = 12 / 32, 20 / 32
	local function AddPiece(left, right, top, bottom)
		local piece = card:CreateTexture(nil, "BORDER")
		piece:SetTexture("Interface\\AddOns\\BetterFriendlist\\Textures\\Skinning\\task-card-edge.tga")
		piece:SetTexCoord(left, right, top, bottom)
		if piece.SetSnapToPixelGrid then piece:SetSnapToPixelGrid(false) end
		if piece.SetTexelSnappingBias then piece:SetTexelSnappingBias(0) end
		if piece.SetRoundLayoutToNearestPixel then piece:SetRoundLayoutToNearestPixel(true) end
		pieces[#pieces + 1] = piece
		return piece
	end

	local corners = {
		TOPLEFT = AddPiece(0, near, 0, near),
		TOPRIGHT = AddPiece(far, 1, 0, near),
		BOTTOMLEFT = AddPiece(0, near, far, 1),
		BOTTOMRIGHT = AddPiece(far, 1, far, 1),
	}
	for point, corner in pairs(corners) do
		corner:SetPoint(point)
	end

	local function AnchorEdge(edge, from, fromPoint, to, toPoint)
		edge:SetPoint(from, corners[from], fromPoint)
		edge:SetPoint(to, corners[to], toPoint)
		return edge
	end

	card.borderCorners = corners
	card.borderEdges = {
		top = AnchorEdge(AddPiece(near, far, 0, near), "TOPLEFT", "TOPRIGHT", "TOPRIGHT", "TOPLEFT"),
		bottom = AnchorEdge(AddPiece(near, far, far, 1), "BOTTOMLEFT", "BOTTOMRIGHT", "BOTTOMRIGHT", "BOTTOMLEFT"),
		left = AnchorEdge(AddPiece(0, near, near, far), "TOPLEFT", "BOTTOMLEFT", "BOTTOMLEFT", "TOPLEFT"),
		right = AnchorEdge(AddPiece(far, 1, near, far), "TOPRIGHT", "BOTTOMRIGHT", "BOTTOMRIGHT", "TOPRIGHT"),
	}
	return pieces
end

function Review:CreateHome()
	local home = CreateFrame("Frame", nil, self.frame.MainInset)
	home:SetHeight(1)
	home.BFL_AccentTextures = {}
	home.BFL_AccentFontStrings = {}
	home.BFL_SecondaryAccentFontStrings = {}

	home.title = TopText(home, "BetterFriendlistFontLarge", "BetterFriendlist", 12, 14)
	home.version = Label(home, "BetterFriendlistFontDisableSmall", string.format(L.CHANGELOG_HEADER_VERSION, BFL.VERSION))
	home.version:SetPoint("LEFT", home.title, "RIGHT", 12, 0)
	home.intro = Label(home, "BetterFriendlistFontHighlight", Text("SETTINGS_LEGACY_HOME_WELCOME"))
	home.intro:SetPoint("TOPLEFT", home.title, "BOTTOMLEFT", 0, -10)

	home.taskArea = CreateFrame("Frame", nil, home)
	home.taskArea:SetPoint("RIGHT", home, "RIGHT", -12, 0)
	home.tasks = {}
	for index, task in ipairs(homeTasks) do
		local card = CreateFrame("Button", nil, home.taskArea)
		card.BFL_DarkNoButtonChrome = true
		local border = CreateTaskCardBorder(card)
		local function SetBorderColor(r, g, b, a)
			for _, piece in ipairs(border) do
				piece:SetVertexColor(r, g, b, a)
			end
		end
		SetBorderColor(1, 1, 1, 0.16)
		card:HookScript("OnEnter", function()
			SetBorderColor(1, 0.82, 0.3, 0.40)
		end)
		card:HookScript("OnLeave", function()
			SetBorderColor(1, 1, 1, 0.16)
		end)
		card.title = Label(card, "BetterFriendlistFontNormal", Text(task.title))
		card.desc = Label(card, "BetterFriendlistFontHighlightSmall", Text(task.desc))
		card:SetScript("OnClick", function() self:Navigate(task.route) end)
		home.tasks[index] = card
	end

	local changelog = BFL:GetModule("Changelog")
	local rule = home:CreateTexture(nil, "ARTWORK")
	rule:SetPoint("TOPLEFT", home.taskArea, "BOTTOMLEFT", 0, -12)
	rule:SetPoint("RIGHT", home, "RIGHT", -12, 0)
	rule:SetHeight(1)
	rule:SetColorTexture(1, 1, 1, 0.14)
	home.rule = rule
	home.release = CreateFrame("Frame", nil, self.pageFrame)
	home.release:SetAllPoints()
	home.releaseTitle = Label(home.release, "BetterFriendlistFontNormalLarge", Text("SETTINGS_CENTER_PAGE_CHANGELOG"))
	home.releaseTitle:SetPoint("TOPLEFT", 12, -8)
	home.notes = CreateFrame("Frame", nil, home.release)
	home.notes:SetPoint("TOPLEFT", home.releaseTitle, "BOTTOMLEFT", 0, -6)
	home.notes:SetPoint("RIGHT", -8, 0)
	home.notes:SetHeight(1)
	self.home = home

	home.entries = changelog:CreateReleaseEntries(home.notes, home, function() self:RefreshHeight() end)
end

function Review:LayoutHome()
	local home = self.home
	local width = self.content:GetWidth() - 24
	home.intro:SetWidth(width)
	local columns = width >= 570 and 3 or 1
	local compact = columns == 1 and self.frame:GetHeight() < 520
	home.intro:SetShown(not compact)
	home.taskArea:SetPoint("TOPLEFT", compact and home.title or home.intro, "BOTTOMLEFT", 0, compact and -8 or -14)
	local gap = compact and 6 or 8
	local cardWidth = (width - gap * (columns - 1)) / columns
	-- The outline is 2 of the 12 source pixels in each slice. Keep at least
	-- six screen pixels per slice so the straight runs never drop below one.
	local borderSize = PixelUtil and PixelUtil.GetNearestPixelSize
		and PixelUtil.GetNearestPixelSize(7, home.taskArea:GetEffectiveScale(), 6) or 7
	local y = 0
	for first = 1, #home.tasks, columns do
		local height = 0
		for index = first, math.min(#home.tasks, first + columns - 1) do
			local card = home.tasks[index]
			card:ClearAllPoints()
			card:SetPoint("TOPLEFT", (index - first) * (cardWidth + gap), -y)
			card:SetWidth(cardWidth)
			for _, corner in pairs(card.borderCorners) do
				corner:SetSize(borderSize, borderSize)
			end
			local edges = card.borderEdges
			edges.top:SetHeight(borderSize)
			edges.bottom:SetHeight(borderSize)
			edges.left:SetWidth(borderSize)
			edges.right:SetWidth(borderSize)
			local textWidth = cardWidth - 28
			card.title:SetPoint("TOPLEFT", 14, compact and -7 or -11)
			card.desc:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, compact and -2 or -4)
			card.title:SetWidth(textWidth)
			card.desc:SetWidth(textWidth)
			local titleHeight = math.max(card.title:GetStringHeight(), card.title:GetUnboundedStringWidth() > textWidth and 30 or 16)
			local minDescHeight = columns == 1 and (card.desc:GetUnboundedStringWidth() > textWidth and 27 or 17) or 35
			local descHeight = math.max(card.desc:GetStringHeight(), minDescHeight)
			card.title:SetHeight(titleHeight)
			card.desc:SetHeight(descHeight)
			card.title:SetJustifyV("TOP")
			card.desc:SetJustifyV("TOP")
			height = math.max(height, titleHeight + descHeight + (compact and 19 or 27))
		end
		for index = first, math.min(#home.tasks, first + columns - 1) do
			home.tasks[index]:SetHeight(height)
		end
		y = y + height + gap
	end
	home.taskArea:SetHeight(y - gap)
	BFL:GetModule("Changelog"):ApplySurfaceAccent(home)
end

function Review:ShowHome(section)
	self:ClearSearch()
	self:ClearPage()
	self:UpdateNavigation(Catalog.categories[1])
	self:ShowPageFrame()
	if not self.home then
		self:CreateHome()
	end
	self.message:Hide()
	self.home:Show()
	self.home.release:Show()
	BFL:GetModule("Changelog"):RefreshReleaseBadges(self.home.entries)
	self:Layout()
	self:ResetScroll()
	if section then
		self:Focus(self.home[section])
	end
end

function Review:Navigate(route, hit)
	local homeTarget = route == "help" and hit and Catalog.homeTargets[hit.key]
	if homeTarget == "support" then
		self:ShowHome()
		self.supportButtons[1]:Click()
		return
	end
	if homeTarget then
		self:ShowHome(homeTarget)
		return
	end
	local page = Catalog.pages[route]
	if not page or not IsRouteVisible(route) then
		self:ShowHome()
		return
	end
	local enabled, reason = self.settings:GetLegacyTabAvailability(page[1])
	local requiredTheme = route == "theme" and hit and Catalog.themeSections[hit.section]
	local themeRequirement
	if requiredTheme then
		local theme = BFL:GetEffectiveTheme()
		if requiredTheme and theme ~= requiredTheme then
			themeRequirement = Text(requiredTheme == "dark" and "SETTINGS_THEME_DARK" or "SETTINGS_THEME_CUSTOM")
		end
		if themeRequirement then enabled, reason = false, "theme" end
	end
	if enabled and route == "rowFonts" and hit and hit.section == "SETTINGS_FONT_TABS_TITLE" then
		local friendsUI = BFL:GetModule("FriendsUI")
		if friendsUI and friendsUI:IsModernActive() then
			enabled, reason = false, "legacy"
		end
	end
	if reason == "client" then
		self:ShowHome()
		return
	end
	if reason == "beta" then
		self:Navigate("advanced", { key = "SETTINGS_BETA_FEATURES_ENABLE", section = "SETTINGS_BETA_FEATURES_TITLE" })
		return
	end
	self:ClearSearch()
	self:ClearPage()
	self.route = route
	self.detailsOpen = hit and Catalog.details[hit.section] == true or false
	if not enabled then
		self:UpdateNavigation(GetRouteCategory(route))
		self:ShowPageFrame()
		local prerequisite = reason == "legacy" and "SETTINGS_LEGACY_NEEDS_CLASSIC_TABS" or "SETTINGS_LEGACY_NEEDS_MODERN"
		self.message:SetText(themeRequirement and Text("SETTINGS_LEGACY_NEEDS_THEME"):format(themeRequirement) or Text(prerequisite))
		if reason == "theme" then
			self:ListButton(1, Text("SETTINGS_THEME_DROPDOWN"), function() self:Navigate("theme") end)
		else
			self:ListButton(1, Text("SETTINGS_FRIENDS_UI_STYLE_HEADER"), function() self:Navigate("layout") end)
		end
		self:Layout()
		self:ResetScroll()
		return
	end

	self.sample, self.sampleIndex = page.sample, 1
	if route == "notifications" then
		self.toastExpanded = self.toastExpanded or {}
		local group = hit and ToastGroup(hit.section, hit.key)
		if group then self.toastExpanded[group] = true end
		local current = self.settings.editingQuickJoinLines == true
		local quickJoin = hit and hit.toastQuickJoin
		if hit and quickJoin == nil then quickJoin = Catalog.toastTabs[hit.key] end
		if quickJoin == nil then quickJoin = current end
		if not BFL.IsMainline then quickJoin = false end
		if quickJoin ~= current then
			local notifications = BFL:GetModule("Notifications")
			if notifications.editing then notifications:Clear() end
			-- The tab choice changes the controls without changing the saved settings version.
			self.content.GeneralTab.BFL_BuiltSettingsPage = nil
		end
		self.settings.editingQuickJoinLines = quickJoin
	end
	local filterMode = route == "filters" and hit and Catalog.filterSearchModes[hit.key]
	if filterMode then
		local filterTab = self.content.FilterSortTab
		filterTab.bflSmartHelp = hit.smart
		-- A search hit targets a manager control. Keep pending drafts accessible there.
		if filterTab.bflQuickSession then self.settings.QuickFilterDrafts:Close(filterTab) end
		filterTab.bflBuilderKind = filterMode
		filterTab.bflFilterSortCreate = nil
	end
	self:UpdateNavigation(GetRouteCategory(route))
	self:Layout()
	self.settings:SelectCategory(page[1])
	self:RefreshHeight()
	self:ResetScroll()

	if hit then
		local frame = hit.anchor and self.anchorRows[hit.anchor]
		local row
		if not frame and hit.key then
			frame, row = FindVisibleControl(self, hit.key, hit.section)
			local fallback = Catalog.searchFallbacks[hit.key]
			if not frame and fallback then
				frame, row = FindVisibleControl(self, fallback[1], fallback[2])
			end
			if not frame and route == "help" then
				local label = Normalize(Text(hit.key))
				for _, button in ipairs(self.helpButtons) do
					if FindLabel(button, label, 0) then
						frame = button
						break
					end
				end
			end
		end
		frame = frame or self.sectionRows[hit.section]
		self:Focus(frame, row or frame, hit.key)
	end
end

function Review:OpenLegacyRoute(tab, anchor)
	local route = Catalog.links[anchor] or Catalog.tabRoutes[tab or 1]
	local section = anchor == "friendInfoFormatting" and "SETTINGS_INFO_FORMAT_HEADER" or nil
	self:Navigate(route, anchor and { anchor = anchor, section = section } or nil)
end

local function Matches(words, text)
	for _, word in ipairs(words) do
		if not text:find(word, 1, true) then
			return false
		end
	end
	return #words > 0
end

local function SearchLabelScore(words, query, label)
	local name = Normalize(label):gsub("%s+", " ")
	if name == query then return 50 end
	if not Matches(words, name) then return 0 end
	local tokens = " " .. name:gsub("%p", " ")
	for _, word in ipairs(words) do
		if not tokens:find(" " .. word, 1, true) then return 20 end
	end
	return 30
end

local MAX_SEARCH_SELECTIONS = 128
local MAX_SEARCH_USES = 10
local MAX_LEARNED_QUERY_BYTES = 128

function Review:OpenSearchResult(query, hit)
	local db = BFL:GetModule("DB")
	if db and #query <= MAX_LEARNED_QUERY_BYTES then
		local history = db:Get("settingsSearchSelections")
		if type(history) ~= "table" then
			history = {}
			db:Set("settingsSearchSelections", history)
		end
		local uses = 0
		for index, selection in ipairs(history) do
			if type(selection) == "table" and selection.query == query and selection.id == hit.id then
				uses = tonumber(selection.uses) or 0
				table.remove(history, index)
				break
			end
		end
		table.insert(history, 1, { query = query, id = hit.id, uses = math.min(uses + 1, MAX_SEARCH_USES) })
		while #history > MAX_SEARCH_SELECTIONS do table.remove(history) end
	end
	self:Navigate(hit.route, hit)
end

function Review:SubmitSearch(editBox)
	editBox:ClearFocus()
	local first, second = self.listButtons[1], self.listButtons[2]
	if self.searchActive and first and first.settingHit and first:IsShown()
		and not (second and second.settingHit and second:IsShown()) then
		first:Click()
	end
end

function Review:ShowResults(query)
	self.searchActive = true
	self:ClearPage()
	self:UpdateNavigation(Catalog.categories[1])
	self:ShowPageFrame()
	local words = {}
	for word in Normalize(query):gmatch("%S+") do
		words[#words + 1] = word
	end
	query = table.concat(words, " ")
	local uses = {}
	local db = BFL:GetModule("DB")
	local history = db and db:Get("settingsSearchSelections")
	if type(history) == "table" then
		for _, selection in ipairs(history) do
			if type(selection) == "table" and selection.query == query and type(selection.id) == "string" then
				uses[selection.id] = math.max(0, math.min(tonumber(selection.uses) or 0, MAX_SEARCH_USES))
			end
		end
	end
	local hits = {}
	-- Task shortcuts are based only on static catalog terms. Never index names, notes or saved rules.
	local _, filterReason = self.settings:GetLegacyTabAvailability(Catalog.pages.filters[1])
	local smartTerms = Text("QF_SMART_GROUP") .. " " .. Text("SETTINGS_SMART_TERMS") .. " Smart Groups"
	local smart = Matches(words, Normalize(smartTerms))
	local filterTask = Matches(words, Normalize(Text("SETTINGS_QUICK_FILTER") .. " " .. Text("FILTER_BUILDER_FILTERS") .. " QuickFilters"))
	if filterReason == "beta" and (smart or filterTask) then
		hits[#hits + 1] = {
			id = "advanced/filterPrerequisite", route = "advanced", section = "SETTINGS_BETA_FEATURES_TITLE",
			key = "SETTINGS_BETA_FEATURES_ENABLE", label = Text("SETTINGS_BETA_FEATURES_ENABLE"),
			path = Text(smart and "QF_SMART_GROUP" or "FILTER_BUILDER_FILTERS"), score = 30,
		}
	elseif not filterReason and (smart or filterTask) then
		hits[#hits + 1] = {
			id = "filters/create", route = "filters", section = "SETTINGS_TAB_FILTER_SORT", smart = smart,
			key = "FILTER_BUILDER_ADD_FILTER", label = Text("FILTER_BUILDER_ADD_FILTER"),
			path = Text(smart and "QF_SMART_GROUP" or "SETTINGS_TAB_FILTER_SORT"), score = 30,
		}
	end
	local packs = BFL:GetModule("ClassIconPacks")
	local hasClassIconChoices = packs and packs:HasChoices()
	local characters = BFL:GetModule("KnownCharacters")
	local hasSpecColors = characters and characters.HasSpecCatalog and characters:HasSpecCatalog()
	local currentTheme = BFL:GetEffectiveTheme()
	local customFormatSections = {
		SETTINGS_NAME_FORMAT_HEADER = db and db:Get("nameFormatPreset") == "custom",
		SETTINGS_INFO_FORMAT_HEADER = db and db:Get("infoFormatPreset") == "custom",
	}
	for _, category in ipairs(Catalog.categories) do
		for index = 3, #category do
			local route = category[index]
			local page = Catalog.pages[route]
			local _, reason = self.settings:GetLegacyTabAvailability(page[1])
			if not IsHiddenPage(reason) and IsRouteVisible(route) then
				local pageLabel = Text(page[2])
				local categoryLabel = Text(category[2])
				local path = categoryLabel .. " / " .. pageLabel
				local pageScore = SearchLabelScore(words, query, pageLabel)
				pageScore = pageScore > 0 and pageScore + 5 or (Matches(words, Normalize(path)) and 5 or 0)
				for section, keys in pairs(Catalog.search[route] or {}) do
					local sectionName = section ~= page[2] and OptionalText(section) or nil
					for _, key in ipairs(keys) do
						local label = Text(key)
						local localizedDescription = OptionalText(key .. "_DESC") or OptionalText(key .. "_TOOLTIP_DESC") or ""
						local alias = Catalog.aliases[key] and Text(Catalog.aliases[key]) or ""
						if route == "automatic" and (key == "GROUP_FAVORITES" or key == "GROUP_INGAME" or key == "GROUP_RECENTLY_ADDED") then
							alias = Text("SETTINGS_SHOW_GROUP_FMT"):format(label) .. " " .. Text("SETTINGS_GROUP_MANAGEMENT")
						end
						local context = sectionName and section ~= key and sectionName or ""
						local terms = Normalize(table.concat({ label, localizedDescription, alias, context }, " "))
						local ruleset = key == "SETTINGS_SHOW_RULESET_NAME" or key == "SETTINGS_GRAY_OTHER_RULESETS" or key == "BROKER_COLUMN_RULESET"
							or key == "BROKER_SETTINGS_RULESET_COLOR"
						local realm = key == "SETTINGS_SHOW_REALM_NAME" or key == "BROKER_COLUMN_REALM"
							or key == "BROKER_SETTINGS_REALM_COLOR"
						local foreverOnly = ruleset or key == "SETTINGS_SHOW_TITLE_FRIEND_ACCOUNT_NAME"
						local wrongClient = (foreverOnly and not BFL.IsForever) or (realm and BFL.IsForever)
							or (key == "KC_SPEC_COLORS" and not hasSpecColors)
							or (route == "notifications" and not BFL.IsMainline
								and (Catalog.toastTabs[key] or key == "NOTIF_FORMAT_SWITCH"))
						local hiddenFormatColor = (key == "SETTINGS_FORMAT_COLOR_FIELD" or key == "SETTINGS_FORMAT_FIELD_COLOR")
							and not customFormatSections[section]
						local hiddenClassIconStyle = key == "TABLE_CLASS_ICON_STYLE" and not hasClassIconChoices
						local hiddenLegacyTooltip = key == "SETTINGS_LEGACY_FRIEND_TOOLTIP"
							and not (BFL.CanUseModernFriendTooltip and BFL:CanUseModernFriendTooltip())
						if not wrongClient and not hiddenFormatColor and not hiddenClassIconStyle and not hiddenLegacyTooltip and Matches(words, terms) then
							local score = math.max(10, SearchLabelScore(words, query, label))
							local theme = Catalog.themeSections[section]
							if theme == currentTheme then score = score + 1 end
							if key == page[2] and section == key then
								pageScore = math.max(pageScore, score)
							else
								local id = route .. "/" .. section .. "/" .. key
								local hitPath = context ~= "" and (path .. " / " .. context) or path
								hits[#hits + 1] = {
									id = id, route = route, key = key, section = section, label = label, path = hitPath,
									score = score + ((not theme or theme == currentTheme) and (uses[id] or 0) * 2 or 0),
								}
							end
						end
					end
				end
				if pageScore > 0 then
					hits[#hits + 1] = {
						id = route, route = route, label = pageLabel, path = categoryLabel,
						score = pageScore + (uses[route] or 0) * 2,
					}
				end
			end
		end
	end
	table.sort(hits, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		if a.label ~= b.label then
			return a.label < b.label
		end
		return a.id < b.id
	end)
	self.message:SetText(Text(#hits > 0 and "SETTINGS_LEGACY_RESULTS" or "SETTINGS_LEGACY_NO_RESULTS"))
	for i, hit in ipairs(hits) do
		local button = self:ListButton(i, hit.label, function()
			self:OpenSearchResult(query, hit)
		end, hit.path, hit.route)
		button.settingHit = hit
	end
	self:Layout()
	self:ResetScroll()
end

function Review:LayoutSupport(width)
	local changelog = BFL:GetModule("Changelog")
	local friendsUI = BFL.IsMainline and BFL:GetModule("FriendsUI")
	local style = friendsUI and friendsUI:IsModernActive() and "modern" or "legacy"
	local buttons = self.supportStyles[style]
	if not buttons then
		buttons = changelog:CreateSupportButtons(self.support, self.support, style == "modern")
		self.supportStyles[style] = buttons
		local settingsStyle = BFL:GetModule("LegacySettingsStyle")
		if settingsStyle then settingsStyle:SkinActions(buttons) end
	end
	if self.supportButtons and self.supportButtons ~= buttons then
		for _, button in ipairs(self.supportButtons) do button:Hide() end
	end
	self.supportButtons = buttons
	local maxWidth = (width - 40) / #buttons
	local offset = 0
	for index = #buttons, 1, -1 do
		local button = buttons[index]
		local buttonWidth = math.min(maxWidth, math.max(76, button:GetFontString():GetUnboundedStringWidth() + 37))
		button:SetPoint("RIGHT", -offset, 0)
		button:SetSize(buttonWidth, 25)
		button:Show()
		offset = offset + buttonWidth + 7
	end
	self.support:Show()
	changelog:ApplySurfaceAccent(self.support)
end

function Review:Create(frame, settings)
	self.frame, self.settings = frame, settings
	self.scroll = frame.ContentScrollFrame
	self.content = self.scroll.Content
	self.sidebar = CreateFrame("Frame", nil, frame.CategoryList)
	self.sidebar:SetAllPoints()
	self.navButtons = {}
	self.subButtons = {}
	self.visibleNavRows = {}
	for index, category in ipairs(Catalog.categories) do
		self.navButtons[index] = NavigationRow(self.sidebar, Text(category[2]), function()
			if not self.route or GetRouteCategory(self.route) ~= category then
				self:Navigate(category[3])
			end
		end)
	end
	local maxPages = 0
	for _, category in ipairs(Catalog.categories) do maxPages = math.max(maxPages, #category - 2) end
	for index = 1, maxPages do
		self.subButtons[index] = NavigationRow(self.sidebar, "", function(row)
			if row.route ~= self.route or self.pageFrame:IsShown() then
				self:Navigate(row.route)
			end
		end, 18, true)
		self.subButtons[index]:Hide()
	end

	local inset = frame.MainInset
	self.support = CreateFrame("Frame", nil, inset)
	self.support.BFL_AccentTextures = {}
	self.support:SetPoint("BOTTOMLEFT", 10, 4)
	self.support:SetPoint("BOTTOMRIGHT", -12, 4)
	self.support:SetHeight(31)
	self.supportStyles = {}
	self.search = CreateFrame("EditBox", nil, inset, "SearchBoxTemplate")
	self.search:SetAutoFocus(false)
	self.search:SetJustifyH("LEFT")
	-- Match the placeholder anchors from SearchBoxTemplate.
	self.search:SetTextInsets(16, 20, 0, 0)
	self.search:SetPoint("TOPLEFT", 14, -8)
	self.search:SetPoint("TOPRIGHT", -12, -8)
	self.search:SetHeight(24)
	self.search:SetFrameLevel(self.scroll:GetFrameLevel() + 3)
	self.readPageButton = TextLink(inset, Text("SETTINGS_NEW_READ_PAGE"), function()
		BFL:GetModule("SettingsNewFlags"):MarkPageRead(self)
	end, true)
	self.readPageButton:SetPoint("TOPRIGHT", -12, -8)
	self.readPageButton:SetFrameLevel(self.search:GetFrameLevel())
	self.readPageButton:SetWidth(math.ceil(self.readPageButton.label:GetUnboundedStringWidth()) + 6)
	self.readPageButton:Hide()
	if self.search.Instructions then
		self.search.Instructions:SetText(Text("SETTINGS_LEGACY_SEARCH"))
	end
	self.search:HookScript("OnEnterPressed", function(editBox)
		self:SubmitSearch(editBox)
	end)
	self.search:HookScript("OnTextChanged", function(editBox)
		if not self.active or self.clearingSearch then
			return
		end
		local query = editBox:GetText() or ""
		if Normalize(query) ~= "" then
			self:ShowResults(query)
		elseif self.searchActive then
			self:ShowHome()
		end
	end)

	self.pageFrame = CreateFrame("Frame", nil, self.content)
	self.pageFrame:SetAllPoints()
	self.message = Label(self.pageFrame, "BetterFriendlistFontHighlight", "")
	self.message:SetPoint("TOPLEFT", 8, -8)
	self.message:SetPoint("TOPRIGHT", -8, -8)
	self.listButtons = {}
	self.detailsButton = DisclosureButton(self.content, function()
		self.detailsOpen = not self.detailsOpen
		local page = Catalog.pages[self.route]
		self:OnBuilt(self.content[Catalog.tabs[page[1]]])
	end)

	self.helpButtons = {
		TextLink(self.content, Text("SETTINGS_CENTER_HELP_SUPPORT"), function()
			self.supportButtons[1]:Click()
		end),
		TextLink(self.content, Text("CHANGELOG_TITLE"), function()
			self:ShowHome("releaseTitle")
		end),
		TextLink(self.content, Text("SETTINGS_GROUP_MANAGEMENT"), function()
			self:Navigate("automatic")
		end),
		TextLink(self.content, Text("SETTINGS_NAME_FORMAT_HEADER"), function()
			self:Navigate("rows", { key = "SETTINGS_NAME_FORMAT_HEADER" })
		end),
		TextLink(self.content, Text("SETTINGS_TAB_FRIEND_TAGS"), function()
			self:Navigate("tags")
		end),
	}
	self.helpButtons[1].BFL_SearchLabels = { Text("SETTINGS_CENTER_HELP_SUPPORT") }
	self.helpButtons[2].BFL_SearchLabels = { Text("CHANGELOG_TITLE") }
	self.helpButtons[3].BFL_SearchLabels = { Text("SETTINGS_GROUP_MANAGEMENT") }
	self.helpButtons[3].BFL_SettingDescriptions = { Text("SETTINGS_GUIDE_EMPTY_GROUPS") }
	self.helpButtons[4].BFL_SearchLabels = { Text("SETTINGS_NAME_FORMAT_HEADER") }
	self.helpButtons[4].BFL_SettingDescriptions = { settings:GetFormatFieldDescription(false) }
	self.helpButtons[5].BFL_SearchLabels = { Text("SETTINGS_TAB_FRIEND_TAGS") }
	self.helpButtons[5].BFL_SettingDescriptions = { Text("FRIEND_TAGS_ENABLE_DESC") }
	-- Help rows are prepended in OnBuilt, so the first question is added last.
	local function Question(label, hint, route, section, key)
		local link = TextLink(self.content, Text(label), function()
			self:Navigate(route, { key = key, section = section })
		end)
		link.BFL_SearchLabels = { Text(label) }
		link.BFL_SettingDescriptions = { Text(hint) }
		self.helpButtons[#self.helpButtons + 1] = link
	end
	Question("HELP_STREAM_VISIBILITY", "SETTINGS_GUIDE_STREAM_ACTIVE", "stream", "SETTINGS_PRIVACY_OPTIONS", "SETTINGS_LEGACY_TASK_STREAM")
	Question("HELP_CHANGE_ORDER", "SETTINGS_GUIDE_SORT_ORDER", "automatic", "SETTINGS_GROUP_MANAGEMENT", "SORT_PRIMARY_LABEL")
	Question("HELP_FIND_FRIEND", "HELP_FIND_FRIEND_HINT", "automatic", "SETTINGS_GROUP_MANAGEMENT", "SETTINGS_QUICK_FILTER")
	for _, button in ipairs(self.helpButtons) do
		button:Hide()
	end

	local highlight = self.content:CreateTexture(nil, "OVERLAY")
	highlight:Hide()
	self.highlight = highlight

	local previewTemplate = BFL.IsMainline and "ButtonFrameBaseTemplate" or "InsetFrameTemplate"
	self.preview = CreateFrame("Frame", nil, inset)
	self.preview.BFL_DarkManagedSubtree = true
	-- A complete Friends Frame sample brings its own chrome.
	local shell = CreateFrame("Frame", nil, self.preview, previewTemplate)
	self.previewShell = shell
	shell:SetAllPoints(self.preview)
	shell:SetFrameLevel(math.max(0, self.preview:GetFrameLevel() - 1))
	if BFL.IsMainline then
		ButtonFrameTemplate_HidePortrait(shell)
		shell.BFL_PreviewWindowBorder = true
		shell.Bg:Hide()
		shell.TopTileStreaks:Hide()
		shell.TitleContainer:Hide()
		shell.CloseButton:Hide()
	end
	self.preview:SetHeight(125)
	self.preview:Hide()
	local help = CreateFrame("Frame", nil, inset)
	self.hoverHelp = help
	local helpTitle = TopText(help, "BetterFriendlistFontNormal", Text("SETTINGS_GUIDE_TITLE"), 14, 12)
	help.pinButton = TextLink(help, Text("SETTINGS_GUIDE_PIN"), function()
		local row = self.guideRow
		for slot, entry in pairs(row and row.BFL_SettingGuide or {}) do
			if entry == self.guideEntry then self:ToggleSettingHelpPin(row, slot); break end
		end
	end, true)
	help.pinButton:SetPoint("RIGHT", help, "TOPRIGHT", -14, -20)
	help.pinButton:Hide()
	help:SetScript("OnEvent", function(_, event, button)
		self:HandleSettingHelpClick(event, button)
	end)
	help:SetScript("OnShow", function(frame)
		BFL.Compat.RegisterEvent(frame, "GLOBAL_MOUSE_DOWN")
		BFL.Compat.RegisterEvent(frame, "GLOBAL_MOUSE_UP")
	end)
	help:SetScript("OnHide", function(frame)
		frame:UnregisterAllEvents()
		self.pinPress = nil
	end)
	local divider = BFL:GetModule("LegacySettingsStyle"):CreateRule(help)
	divider:SetPoint("TOPLEFT", helpTitle, "BOTTOMLEFT", 0, -6)
	divider:SetPoint("RIGHT", -14, 0)
	help.scroll = self.settings:CreateSettingsScrollFrame(help)
	help.scroll:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -9)
	help.scroll:SetPoint("BOTTOMRIGHT", -17, 6)
	help.content = CreateFrame("Frame", nil, help.scroll)
	help.content:SetSize(1, 1)
	help.scroll:SetScrollChild(help.content)
	help.sections = {}
	local hoverElapsed = 0
	frame:HookScript("OnUpdate", function(_, elapsed)
		if not self.active then return end
		hoverElapsed = hoverElapsed + elapsed
		if hoverElapsed >= 0.04 then
			hoverElapsed = 0
			self:UpdateSettingHelpHover()
		end
	end)
	hooksecurefunc(BFL_Tooltip, "Show", function(tooltip)
		if self.active and self.guideRowsByFrame and self.hoverHelp:IsShown() then
			local row = self:FindGuideRow(tooltip:GetOwner())
			if row and row:IsVisible() then
				tooltip:Hide()
				if not self:IsHelpInteractionLocked() then
					self:ShowSettingHelp(row, self:GetGuideSlot(row), self.route ~= "friendTabs")
				end
			end
		end
	end)
	help:Hide()
	self.previewTitle = Label(self.preview, "BetterFriendlistFontNormal", Text("SETTINGS_LEGACY_SAMPLE"))
	self.previewTitle:SetPoint("TOPLEFT", 8, -8)
	self.previewTitle:SetPoint("TOPRIGHT", -75, -8)
	local previewRule = BFL:GetModule("LegacySettingsStyle"):CreateRule(self.preview)
	previewRule:SetPoint("TOPLEFT", 8, -28)
	previewRule:SetPoint("TOPRIGHT", -8, -28)
	self.previewRule = previewRule
	self.previewNote = Label(self.preview, "BetterFriendlistFontHighlightSmall", "")
	self.sampleNext = NavigationRow(self.preview, "", function()
		self.sampleGroupID = nil
		self.sampleIndex = self.sampleIndex % self.sampleCount + 1
		if self.sampleViewport then self.sampleViewport:SetVerticalScroll(0) end
		self:QueueSample()
	end, 8, true)
	self.sampleNext:SetSize(66, 23)
	self.sampleNext:SetPoint("TOPRIGHT", -5, -5)
	self.sampleNext.label:SetPoint("RIGHT", -4, 0)
	self.sampleNext.label:SetJustifyH("RIGHT")
	self.sampleNext:Hide()
	self.sampleWidgets = {}

	inset:HookScript("OnSizeChanged", function() self:Layout() end)
	frame:HookScript("OnHide", function(owner)
		-- The friends window can hide its child without closing settings.
		if self.active and owner:IsShown() then
			self:ReleaseSample()
		else
			self:Deactivate()
		end
	end)
	frame:HookScript("OnShow", function()
		if self.active then self:Layout() end
	end)
end

function Review:Open(frame, settings, tab, anchor)
	if self.active then
		if tab or anchor then
			self:OpenLegacyRoute(tab, anchor)
		else
			self:ShowHome()
		end
		return
	end
	local original = {}
	for _, child in ipairs({ frame.CategoryList:GetChildren() }) do
		if child ~= self.sidebar and child:IsShown() then
			original[#original + 1] = child
			child:Hide()
		end
	end
	if not self.frame then
		self:Create(frame, settings)
	end
	self.saved = {
		categories = original,
		width = frame:GetWidth(),
		height = frame:GetHeight(),
		sidebar = frame.CategoryList:GetWidth(),
		contentWidth = self.content:GetWidth(),
		scrollPoints = ReadPoints(self.scroll),
	}
	local frameSettings = BFL:GetModule("FrameSettings")
	frameSettings:InitializeSettingsWindow(frame)
	frameSettings:FitSettingsWindow(frame)
	frame.BFL_ResizeGrip:Show()
	self.active = true
	self.sidebar:Show()
	self.search:Show()
	if tab or anchor then
		self:OpenLegacyRoute(tab, anchor)
	else
		self:ShowHome()
	end
	settings:RefreshVisibleWindowAnchor()
	BFL.FontManager:RefreshWindowFonts()
	local style = BFL:GetModule("LegacySettingsStyle")
	if style then style:Refresh() end
end

function Review:Deactivate()
	if not self.active then
		return
	end
	if self.frame.BFL_StopResize then self.frame.BFL_StopResize() end
	self.active = nil
	BFL:GetModule("SettingsPreviewDock"):Hide()
	if self.frame.BFL_ResizeGrip then self.frame.BFL_ResizeGrip:Hide() end
	self:ClearPage()
	self.search:Hide()
	self.support:Hide()
	self.sidebar:Hide()
	local saved = self.saved
	self.frame:SetSize(saved.width, saved.height)
	self.frame.CategoryList:SetWidth(saved.sidebar)
	self.content:SetWidth(saved.contentWidth)
	self.scroll.BFL_SettingsContentHeight = nil
	RestorePoints(self.scroll, saved.scrollPoints)
	for _, button in ipairs(saved.categories) do
		button:Show()
	end
	self.saved = nil
end
