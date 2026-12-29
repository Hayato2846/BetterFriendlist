local _, namespace = ...
local BFL = namespace.BFL

function BFL.InstallBrokerTooltip(Broker, viewState, sources)
	local LQT = BFL.QTip
	local contextMenuAnchor = CreateFrame("Frame", "BFL_BrokerContextMenuAnchor", UIParent)
	contextMenuAnchor:SetSize(1, 1)
	contextMenuAnchor:EnableMouse(false)
	contextMenuAnchor:SetFrameStrata("TOOLTIP")
	contextMenuAnchor:Hide()
	local AddNameToEditBox, AddTooltipSeparator, ApplyBrokerFooterSeparatorStyle, ApplyElvUISkin, C,
		ClassColorText, CopyFriendTags, CreateBasicTooltip, FOOTER_HEIGHT, FOOTER_HEIGHT_NO_HINTS,
		FormatBrokerDisplay, GetAccentColor, GetBNetFilterGameAccounts, GetBrokerTagFilter, GetDB,
		GetFactionIcon, GetFilterSortRegistry, GetFilteredFriendCounts, GetPreviewFriendCounts,
		GetQuickFilters, GetStatusIcon, GetTitleFriendCustomName, IsForeverFilter, IsPreviewFriendOnline, L,
		MAX_TOOLTIP_HEIGHT, ReleaseDetailTooltip, RemoveElvUISkin, brokerTooltipEventGate,
		tooltipKey, GetBrokerBNetFriend = sources()
	local CreateDetailTooltip
	local GetFriendDisplayName
	local RenderBasicQTipTooltip
	local tagCellProvider

	local function GetDisplayLocation(friend, forSort)
		return BFL.GetWoWAccountLocation(friend.gameAccountInfo or friend, friend.realmName, forSort)
	end

	local function IsWoWRosterFilter(id)
		return id == "wow" or id == "wowonline" or id == "invitable"
	end

	-- Group membership uses the same snapshot as the row. The focused app
	-- remains available separately and does not count as a second game.
	local function ReadFilterAccounts(friend, inviteState, mobileFocus, smartGroups)
		local accounts, alsoPlaying = GetBNetFilterGameAccounts(friend.index, inviteState, mobileFocus)
		if smartGroups and accounts and #accounts > 1 then
			for i = #accounts, 1, -1 do
				local login = accounts[i]
				if not BFL.IsReadableGameAccountInfo or BFL.IsReadableGameAccountInfo(login) then
					local client = login.clientProgram
					if not (BFL.IsSecret and BFL:IsSecret(client))
						and (client == "App" or client == "CLNT" or client == "BSAp") then
						table.remove(accounts, i)
					end
				end
			end
		end
		friend.gameAccounts = accounts
		friend.numGameAccounts = accounts and #accounts
		if mobileFocus then friend.connected = alsoPlaying == true end
	end

	local function GetBrokerBNetUID(account)
		local title = BFL.IsForever and BFL.FriendNotes.GetTitleFriendUID(account)
		return title or ((account.battleTag and account.battleTag ~= "") and ("bnet_" .. account.battleTag))
			or ("bnet_" .. tostring(account.bnetAccountID))
	end

	local function GetBrokerStatus(friend)
		local registry = GetFilterSortRegistry()
		if registry and registry.GetFriendStatusFlags then return registry:GetFriendStatusFlags(friend) end
		return friend.isAFK, friend.isDND
	end

	local function GetSmartGroupHeader(group)
		local icon = group.icon and BFL.FormatIcon and BFL.FormatIcon(group.icon, 13)
		return icon and icon ~= "" and icon .. " " .. group.name or group.name
	end

	local function ShowBrokerGroup(group, friends, hideOffline)
		if not friends or #friends == 0 then return false end
		if not hideOffline or not group or not group.virtualSmartGroup or (group.smartPlan and group.smartPlan.keepsOffline) then return true end
		for _, friend in ipairs(friends) do
			if friend.connected then return true end
		end
		return false
	end

	local function GetFriendsList()
		return BFL:GetModule("FriendsList")
	end

	local function GetGroups()
		return BFL:GetModule("Groups")
	end

	local function GetRosterComparator(settings)
		local registry = GetFilterSortRegistry()
		if not registry or not registry.CreateSortPlan or not registry.CompareFriendsWithSortPlan then return nil end
		local primary = settings and settings.primarySort or "status"
		local secondary = settings and settings.secondarySort or "name"
		local tertiary = settings and settings.enableTertiarySort == true and settings.tertiarySort
		local plan = registry:CreateSortPlan(primary, secondary, false, tertiary)
		return function(a, b)
			return registry:CompareFriendsWithSortPlan(a, b, plan)
		end
	end

	-- Get class color for friend (returns color table or white fallback)
	local function GetClassColorForFriend(friend)
		return BFL.ClassUtils:GetClassColorForFriend(friend)
	end

	local function GetClassIconForFriend(friend, size)
		local classFile = BFL.ClassUtils and BFL.ClassUtils:GetClassFileForFriend(friend)
		return BFL.BrokerUtils.GetClassIcon(classFile, size)
	end

	local function GetBrokerColumnColor(settingKey, settings)
		settings = settings or BetterFriendlistDB
		local color = settings and settings[settingKey]
		if not color then
			return nil
		end

		local r = color.r or color[1]
		local g = color.g or color[2]
		local b = color.b or color[3]
		if not r or not g or not b then
			return nil
		end

		return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
	end

	local function ApplyBrokerColumnColor(text, settingKey, settings)
		if not text or text == "" then
			return text or ""
		end

		local color = GetBrokerColumnColor(settingKey, settings)
		if color then
			return color .. text .. "|r"
		end

		return text
	end

	-- Helper: Smart invite - either invite to group or request to join their group
	local function SmartInviteOrJoin(friendType, data, directOnly)
		if not data then
			return
		end
		local identity = BFL.FriendActions.Capture(data)

		-- An Invitable row promises a direct invitation. Recheck the live
		-- target and permissions, including assistants, before dispatch.
		directOnly = directOnly or (BetterFriendlistDB and BetterFriendlistDB.quickFilter == "invitable")
		local sendInvite = directOnly or UnitIsGroupLeader("player") or not IsInGroup(LE_PARTY_CATEGORY_HOME)

		if friendType == "bnet" then
			-- BNet friend - must be in WoW
			if data.client ~= "WoW" or not data.gameAccountID then
				return
			end
			local friends = BFL:GetModule("FriendsList")
			local guid = friends and friends:GetReadableInviteField(data.gameAccountInfo, "playerGuid")
			local currentGameInfo = BFL.FriendActions.ResolveInvitableGameAccount(identity, data.gameAccountID, guid)
			if not currentGameInfo then return end
			if BFL.IsForever then
				if BFL:IsSecret(data.gameAccountID) then return end
				local allowed, reason
				allowed, reason, currentGameInfo = BFL.ValidateForeverInviteTarget(currentGameInfo)
				if not allowed or not currentGameInfo or currentGameInfo.gameAccountID ~= data.gameAccountID then return end
			end

			if directOnly then
				if not friends or not friends:CanInviteFilteredAccount(currentGameInfo)
					or currentGameInfo.playerGuid ~= guid then return end
				if not guid or guid == "" then
					-- An unpinned account must still be the sole eligible login.
					local _, index = BFL.FriendActions.ResolveBNetIndex(identity)
					if not index then return end
					local allowed, selected = friends:GetInvitableFilterTarget({
						type = "bnet", connected = true, gameAccountInfo = currentGameInfo,
						gameAccounts = GetBNetFilterGameAccounts(index, true),
					})
					if not allowed or not selected or selected.gameAccountID ~= data.gameAccountID
						or selected.playerGuid ~= guid then return end
				end
			end
			if sendInvite then
				BFL.BNInviteFriend(data.gameAccountID)
			else
				local targetName = currentGameInfo and currentGameInfo.characterName or data.characterName
				if not BFL:IsSecret(targetName) and type(targetName) == "string" and targetName ~= "" then
					if BFL.AreRegionalUniqueNamesEnabled() then
						targetName = BFL.NormalizePlayerIdentityName(targetName)
					else
						local realmName = friends and friends:GetReadableInviteField(currentGameInfo, "realmName")
						targetName = BFL.NormalizePlayerIdentityName(targetName, realmName)
					end
					if targetName then BFL.RequestInviteFromUnit(targetName) end
				end
			end
		elseif friendType == "wow" then
			local current = BFL.FriendActions.Resolve(identity)
			if not current then return end
			if directOnly then
				local friends = BFL:GetModule("FriendsList")
				if not friends or not friends:GetInvitableFilterTarget({
					type = "wow", name = current.name, connected = current.connected, guid = current.guid,
				}) then return end
			end
			if BFL.IsForever and BFL.GetForeverRulesetInviteRestriction(data.gameAccountInfo or data) then return end
			local targetName = directOnly and identity.name or data.fullName or data.characterName
			if not targetName then
				return
			end

			if sendInvite then
				BFL.InviteUnit(targetName)
			else
				BFL.RequestInviteFromUnit(targetName)
			end
		end
	end

	local function OpenFriendContextMenu(data)
		if not data then
			return
		end

		-- Position anchor at cursor
		local x, y = GetCursorPosition()
		local scale = UIParent:GetEffectiveScale()
		contextMenuAnchor:ClearAllPoints()
		contextMenuAnchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
		contextMenuAnchor:Show()

		BFL:OpenFriendMenuFallback(contextMenuAnchor, data, true)
	end

	-- Main click handler for friend lines in LibQTip tooltip
	local function OnFriendLineClick(cell, data, mouseButton, directOnly)
		if not data then
			return
		end

		-- LibQTip might not pass mouseButton - we need to get it ourselves!
		local actualButton = mouseButton or (cell and cell.bflLastMouseButton) or (GetMouseButtonClicked and GetMouseButtonClicked())

		if IsAltKeyDown() then
			SmartInviteOrJoin(data.type, data, directOnly)
		elseif IsShiftKeyDown() then
			if data.characterName and (data.type == "wow" or (data.client == "WoW" and data.characterName ~= "")) then
				AddNameToEditBox(data.characterName, data.realmName)
			end
		else
			local friendMenu = BFL:GetModule("NativeFriendMenu")
			if actualButton == "RightButton" then
				OpenFriendContextMenu(data)
			elseif actualButton == "LeftButton" and friendMenu and not InCombatLockdown() then
				friendMenu:ShowWhisperUnavailable()
			end
		end
	end

	local function GetClientEmbeddedIcon(clientProgram, size, previewTexture, subIcon)
		if not clientProgram or clientProgram == "" then
			return ""
		end

		if previewTexture then
			size = size or 14
			return string.format("|T%s:%d:%d:0:0|t ", previewTexture, size, size)
		end

		if BFL.GetClientEmbeddedIcon then
			local icon = BFL:GetClientEmbeddedIcon(clientProgram, size or 14, subIcon)
			if icon and icon ~= "" then
				return icon
			end
		end

		if BNet_GetClientTexture then
			local texturePath = BNet_GetClientTexture(clientProgram)
			if texturePath then
				size = size or 14
				if BNet_GetClientEmbeddedTexture then
					return BNet_GetClientEmbeddedTexture(texturePath, size, size, 0) .. " "
				end
				return string.format("|T%s:%d:%d:0:0|t ", texturePath, size, size)
			end
		end

		return ""
	end

	local function GetFriendGameName(friend)
		if not friend or BFL:IsSecret(friend.connected) or not friend.connected then return "" end
		local gameInfo = friend.gameAccountInfo
		if BFL:IsSecret(gameInfo) or BFL:IsSecret(friend.client) then return "" end
		if not gameInfo and BFL.IsReadableGameAccountInfo(friend.accountInfo) then
			gameInfo = friend.accountInfo.gameAccountInfo
			if BFL:IsSecret(gameInfo) then return "" end
		end
		if gameInfo and not BFL.CanShowGameAccount(gameInfo) then return "" end
		local client = friend.type == "wow" and (BNET_CLIENT_WOW or "WoW")
			or friend.client or (gameInfo and gameInfo.clientProgram)
		if BFL:IsSecret(client) then return "" end
		return BFL.GetGameName(client) or "", client, gameInfo
	end

	local function GetFriendGameDisplay(friend, iconSize)
		local gameName, client, gameInfo = GetFriendGameName(friend)
		if not client then return "" end
		if gameName == "" then gameName = L("UNKNOWN_GAME") end
		local mode = client == (BNET_CLIENT_WOW or "WoW") and BFL.GetTaleboundActivity(gameInfo)
		if mode and mode ~= gameName then gameName = gameName .. " · " .. mode end
		local previewTexture = friend._isMock
			and (friend._previewTitleIcon or (gameInfo and gameInfo._previewTitleIcon))
			or nil
		local icon = GetClientEmbeddedIcon(client, iconSize or 14, previewTexture, gameInfo and gameInfo.subIcon)
		return icon .. gameName, gameName
	end

	local function ApplyGameAccountToFriend(friend, gameInfo)
		if not friend or not gameInfo then
			return
		end

		local client = gameInfo.clientProgram or "App"
		friend.client = client
		friend.isMobile = client == "BSAp"
		friend.wowProjectID = gameInfo.wowProjectID
		friend.timerunningSeasonID = gameInfo.timerunningSeasonID
		friend.gameAccountID = gameInfo.gameAccountID
		friend.gameAccountInfo = gameInfo
		friend.classFilename = gameInfo.classFilename

		if client == (BNET_CLIENT_WOW or "WoW") then
			friend.characterName = gameInfo.characterName or ""
			friend.level = gameInfo.characterLevel or 0
			friend.className = gameInfo.className or "UNKNOWN"
			friend.classID = gameInfo.classID
			local area, realm = BFL.Compat.GetBNetWoWAreaAndRealm(gameInfo)
			friend.area = area or ""
			friend.realmName = realm or ""
			friend.factionName = gameInfo.factionName or ""
			friend.guildName = gameInfo.guildName or ""
		else
			friend.characterName = ""
			friend.level = 0
			friend.className = "UNKNOWN"
			friend.classID = nil
			friend.area = ""
			friend.realmName = ""
			friend.factionName = ""
			friend.guildName = ""
		end
	end

	local function CreateAdvancedTooltip(gameTooltip)
		local registry = GetFilterSortRegistry()
		local filter = registry and registry:NormalizeQuickFilterId(BetterFriendlistDB and BetterFriendlistDB.quickFilter)
		local filterWoW = IsWoWRosterFilter(filter) or IsForeverFilter(filter) or filter == "retail" or filter == "ingame"
		local inviteFilter = filter == "invitable"
		local inviteState = inviteFilter or (registry and registry.QuickFilterUsesInviteState
			and registry:QuickFilterUsesInviteState(filter))
		local custom = registry and registry:GetCustomQuickFilterPlan(filter)
		local Groups, DB, roster = GetGroups(), GetDB(), GetFriendsList()
		local groupsData, tagGroupIds = Groups:GetDisplayGroups("broker")
		local orderedGroups, groupRank = Groups:GetDisplayOrder(groupsData, "broker")
		local context = roster:CreateDisplayGroupContext(DB, groupsData, tagGroupIds, groupRank, true)
		local smartGroups = context.smartGroups
		local ruleFields = custom or smartGroups
		local checkStatus = ruleFields or filter == "hideafk" or filter == "bnet"
		local needInvite = inviteState or context.smartUsesInviteState
		local showOffline = filter == "offline"
		local tagFilter = GetBrokerTagFilter()
		gameTooltip:AddLine(L("BROKER_TITLE"), GetAccentColor(1, 0.82, 0, 1))
		gameTooltip:AddLine(" ")

		-- Read fontColorFriendName as fallback color for names without class color
		local fontColorName = BetterFriendlistDB and BetterFriendlistDB.fontColorFriendName
		local fallbackNameColor = { r = 1, g = 1, b = 1 }
		if fontColorName and fontColorName.r and fontColorName.g and fontColorName.b then
			fallbackNameColor = fontColorName
		end

		local friends = {}
		local private = BFL.StreamerMode and BFL.StreamerMode:IsActive()
		local showTitleFriendAccountName = not private and BetterFriendlistDB
			and BetterFriendlistDB.showTitleFriendAccountName == true

		if BNConnected() and (not BFL.IsBattleNetFriendsListEnabled or BFL.IsBattleNetFriendsListEnabled()) then
			local numBNetTotal, numBNetOnline, favorites, onlineFavorites = BNGetNumFriends()
			-- Mainline lists all favorites first, including offline ones.
			local limit = numBNetTotal
			if numBNetOnline and not (inviteState or ruleFields or showOffline) then
				limit = math.min(limit, numBNetOnline + (favorites or 0) - (onlineFavorites or 0))
			end
			local friendTagsEnabled = BFL.AreBattleNetFriendTagsEnabled and BFL.AreBattleNetFriendTagsEnabled()
			for i = 1, limit do
				local accountInfo, identity = GetBrokerBNetFriend(i, needInvite)
				if accountInfo and (custom or showOffline or (accountInfo.gameAccountInfo and accountInfo.gameAccountInfo.isOnline)) then
					local friendUID = GetBrokerBNetUID(accountInfo)
					local gameInfo = accountInfo.gameAccountInfo or {}
					local privacy = BFL.StreamerMode
					local name = not private and (privacy and privacy.GetDisplayAccountName
						and privacy:GetDisplayAccountName(accountInfo.accountName, accountInfo.battleTag, accountInfo.friendLevel)
						or BFL:GetSafeAccountName(accountInfo.accountName, accountInfo.battleTag))
					table.insert(friends, {
						id = friendUID,
						uid = smartGroups and friendUID or nil,
						type = "bnet",
						index = i,
						bnetAccountID = accountInfo.bnetAccountID,
						bflFriendAction = identity,
						gameAccountInfo = gameInfo,
						accountInfo = accountInfo,
						battleTag = accountInfo.battleTag,
						characterName = gameInfo.characterName,
						note = (private or ruleFields) and BFL.FriendNotes.GetBNetDisplayNote(accountInfo) or nil,
						lastOnlineTime = ruleFields and accountInfo.lastOnlineTime,
						isAFK = checkStatus and accountInfo.isAFK,
						isDND = checkStatus and accountInfo.isDND,
						className = ruleFields and gameInfo.className,
						level = ruleFields and gameInfo.characterLevel,
						area = ruleFields and gameInfo.areaName,
						factionName = ruleFields and gameInfo.factionName,
						guildName = ruleFields and gameInfo.guildName,
						realmName = gameInfo.realmName,
						name = name,
						isFavorite = accountInfo.isFavorite,
						friendLevel = accountInfo.friendLevel,
						friendTags = friendTagsEnabled and CopyFriendTags(accountInfo.friendTags) or nil,
						client = gameInfo.clientProgram or "App",
						wowProjectID = gameInfo.wowProjectID,
						connected = gameInfo.isOnline == true,
						info = {
							name = name,
							level = gameInfo.characterLevel or "??",
							className = gameInfo.className or "UNKNOWN",
							area = gameInfo.areaName or "Unknown",
						},
					})
				end
			end
		end

		local numWoWFriends = (BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0)
		for i = 1, numWoWFriends do
			local friendInfo = BFL.GetWoWFriendInfoByIndex(i)
			if friendInfo and (friendInfo.connected or filter == "wow" or custom or showOffline) then
				local fullName = friendInfo.name or ""
				local normalizedName = BFL:NormalizeWoWFriendName(fullName)
				local friendUID = normalizedName and ("wow_" .. normalizedName) or ("wow_" .. fullName)
				table.insert(friends, {
					id = friendUID,
					uid = smartGroups and friendUID or nil,
					type = "wow",
					index = i,
					name = fullName,
					fullName = fullName,
					guid = friendInfo.guid,
					client = "WoW",
					realmName = BFL.SplitPlayerName and select(2, BFL.SplitPlayerName(normalizedName or fullName)),
					connected = friendInfo.connected,
					afk = checkStatus and friendInfo.afk,
					dnd = checkStatus and friendInfo.dnd,
					className = ruleFields and friendInfo.className,
					level = ruleFields and friendInfo.level,
					area = ruleFields and friendInfo.area,
					note = ruleFields and friendInfo.notes,
					info = {
						name = friendInfo.name or "Unknown",
						level = friendInfo.level or "??",
						className = friendInfo.className or "UNKNOWN",
						area = friendInfo.area or "Unknown",
					},
				})
			end
		end

		local groupedFriends, groupIds, assignedGroups = {}, {}, {}
		local needAccounts = filterWoW or needInvite or (custom and custom.usesGameAccounts) or context.rulesets
			or context.smartUsesGameAccounts
			or (tagGroupIds and next(tagGroupIds) and context.tagFilter == "same_flavor_online")
		for _, friend in ipairs(friends) do
			if friend.type == "bnet" and friend.connected then
				local mobileFocus = not inviteFilter and BetterFriendlistDB and BetterFriendlistDB.treatMobileAsOffline
					and friend.client == "BSAp" and friend.gameAccountInfo
				if needAccounts or mobileFocus then
					ReadFilterAccounts(friend, needInvite, mobileFocus, smartGroups)
				end
			end
			local include, selected = true, nil
			if filterWoW or checkStatus then include, selected = registry:EvaluateQuickFilter(filter, friend) end
			if not (custom or inviteFilter or (filter == "wow" and friend.type == "wow")) then
				include = include and (friend.connected ~= showOffline)
			end
			if include and (not tagFilter or tagFilter(friend)) then
				if inviteFilter and selected then
					ApplyGameAccountToFriend(friend, selected)
					friend.info.level = selected.characterLevel or "??"
					friend.info.className = selected.className or "UNKNOWN"
					friend.info.area = selected.areaName or "Unknown"
				end
				roster:CollectDisplayGroups(friend, context, groupIds, assignedGroups)
				for _, id in ipairs(groupIds) do
					local bucket = groupedFriends[id]
					if not bucket then
						bucket = {}
						groupedFriends[id] = bucket
					end
					bucket[#bucket + 1] = friend
				end
			end
		end

		local compareFriends = GetRosterComparator(BetterFriendlistDB)
		if compareFriends then
			for _, groupFriends in pairs(groupedFriends) do table.sort(groupFriends, compareFriends) end
		end

		local hideOffline = smartGroups and BetterFriendlistDB.hideEmptyGroups and not registry:KeepsOfflineGroupMatches(filter)
		local hasGroups = false
		for _, groupInfo in ipairs(orderedGroups) do
			local groupFriends = groupedFriends[groupInfo.id]
			if ShowBrokerGroup(groupInfo, groupFriends, hideOffline) then
				hasGroups = true
				if groupInfo.virtualSmartGroup then
					local prefix = groupInfo.collapsed and "+ " or ""
					gameTooltip:AddLine(prefix .. GetSmartGroupHeader(groupInfo), GetAccentColor(1, 0.82, 0, 1))
				elseif groupInfo.id == "nogroup" then
					gameTooltip:AddLine(groupInfo.name, 0.7, 0.7, 0.7, 1)
				else
					gameTooltip:AddLine(groupInfo.name, GetAccentColor(1, 0.82, 0, 1))
				end

				for i, friend in ipairs(groupFriends) do
					if groupInfo.virtualSmartGroup and groupInfo.collapsed then break end
					if i > 5 then
						gameTooltip:AddLine(string.format(L("BROKER_AND_MORE"), #groupFriends - 5), 0.7, 0.7, 0.7)
						break
					end

					local info = friend.info
					local showTitleAccount = showTitleFriendAccountName and BFL.GetTitleFriendAccountName(friend)
					local name = (private or showTitleAccount) and GetFriendDisplayName(friend) or info.name or "Unknown"
					local level = info.level or "??"
					local className = info.className or "UNKNOWN"
					local zone = info.area or "Unknown"

					local classColor = RAID_CLASS_COLORS[className] or fallbackNameColor

					gameTooltip:AddDoubleLine(
						string.format("  %s (%s)", name, level),
						zone,
						classColor.r,
						classColor.g,
						classColor.b,
						0.7,
						0.7,
						0.7
					)
				end

				gameTooltip:AddLine(" ")
			end
		end

		if not hasGroups then
			gameTooltip:AddLine(L((inviteState or custom) and "AUTO_RAID_ASSIST_NO_RESULTS" or "BROKER_NO_FRIENDS_ONLINE"), 0.7, 0.7, 0.7)
			gameTooltip:AddLine(" ")
		end

		local wowOnline, wowTotal, bnetOnline, bnetTotal = GetFilteredFriendCounts()
		gameTooltip:AddDoubleLine(
			L("BROKER_TOTAL_LABEL"),
			Broker:FormatFilterCount(filter, wowOnline + bnetOnline, wowTotal + bnetTotal, "BROKER_ONLINE_FRIENDS_COUNT"),
			1,
			1,
			1,
			0,
			1,
			0
		)

		local currentFilter = BetterFriendlistDB and BetterFriendlistDB.quickFilter or "all"
		if GetQuickFilters() then
			local filterText = GetQuickFilters():GetFilterText()
			if filterText then
				currentFilter = filterText
			end
		end
		gameTooltip:AddDoubleLine(L("BROKER_FILTER_LABEL"), currentFilter, 1, 1, 1, 1, 1, 0)

		if BetterFriendlistDB and BetterFriendlistDB.brokerShowHints ~= false then
			gameTooltip:AddLine(" ")
			gameTooltip:AddLine(L("BROKER_HINT_LEFT_CLICK") .. Broker:GetClickHint(BetterFriendlistDB), 0.5, 0.9, 1, 1)
			gameTooltip:AddLine(L("BROKER_TOOLTIP_FOOTER_RIGHT"), 0.5, 0.9, 1, 1)
			gameTooltip:AddLine(L("BROKER_HINT_CYCLE_FILTER_FULL"), 0.5, 0.9, 1, 1)
		end
	end

	-- Replace token case-insensitively in format string
	local function ReplaceTokenCaseInsensitive(str, token, value)
		local pattern = "%%"
		for i = 1, #token do
			local c = token:sub(i, i)
			if c:match("%a") then
				pattern = pattern .. "[" .. c:upper() .. c:lower() .. "]"
			else
				pattern = pattern .. c
			end
		end
		pattern = pattern .. "%%"

		local safeValue = value:gsub("%%", "%%%%")
		return str:gsub(pattern, safeValue)
	end

	-- Check if token exists case-insensitively
	local function HasTokenCaseInsensitive(str, token)
		local pattern = "%%"
		for i = 1, #token do
			local c = token:sub(i, i)
			if c:match("%a") then
				pattern = pattern .. "[" .. c:upper() .. c:lower() .. "]"
			else
				pattern = pattern .. c
			end
		end
		pattern = pattern .. "%%"
		return str:find(pattern) ~= nil
	end

	-- Helper: Get display name (respects nameDisplayFormat and tokens)
	local function GetBrokerNickname(friend)
		if friend.settingsSample then
			return friend.sampleNickname or ""
		end
		local DB = GetDB()
		return DB and DB:GetNickname(friend.id) or ""
	end

	GetFriendDisplayName = function(friend)
		local isStreamerMode = BFL.StreamerMode and BFL.StreamerMode:IsActive()

		local DB = GetDB()
		local format = DB and DB:GetNameFormatString() or "%name%"

		-- 1. Prepare Data
		local name = "Unknown"
		local battletag = friend.battleTag
		if BFL:IsSecret(battletag) then battletag = nil end
		local privacy = BFL.StreamerMode
		if privacy and privacy.IsBattleTagMasked and privacy:IsBattleTagMasked() then
			battletag = privacy:MaskAccountName(battletag)
		end
		battletag = battletag or ""
		local note = friend.note
		if BFL:IsSecret(note) or not note then note = "" end
		local nickname = GetBrokerNickname(friend)
		local characterName = ""
		local realmName, locationKind = GetDisplayLocation(friend)

		if friend.type == "bnet" then
			characterName = friend.characterName
			if not BFL:IsSecret(characterName) and characterName == nil then characterName = friend.toonName end
			if BFL:IsSecret(characterName) or type(characterName) ~= "string" then characterName = "" end

			if isStreamerMode then
				local friends = BFL:GetModule("FriendsList")
				local mode = BetterFriendlistDB and BetterFriendlistDB.streamerModeNameFormat or "battletag"
				if friends and friends.ResolveStreamerAccountName then
					local source
					name, source = friends:ResolveStreamerAccountName(mode, battletag, nickname, note, characterName, friend)
					if source == "titleAccount" then
						nickname, battletag = "", ""
						if characterName ~= "" then
							format = BFL.GetTitleFriendNameFormat(format, characterName, name, nickname, battletag)
						end
					end
				else
					name = (BFL.L and BFL.L.UNKNOWN) or UNKNOWN or "Unknown"
				end
			else
				local alias = friend.titleCustomName
				if BFL:IsSecret(alias) or type(alias) ~= "string" or alias == "" then alias = nil end
				local titleAccountName = BetterFriendlistDB and BetterFriendlistDB.showTitleFriendAccountName == true
					and BFL.GetTitleFriendAccountName(friend)
				name = titleAccountName or alias
					or (privacy and privacy.GetDisplayAccountName and privacy:GetDisplayAccountName(friend.accountName, friend.battleTag, friend.friendLevel))
					or BFL:GetSafeAccountName(friend.accountName, friend.battleTag)
				if not titleAccountName and characterName ~= "" and BFL.IsTitleFriend(friend) then
					format = BFL.GetTitleFriendNameFormat(format, characterName, alias, nickname, battletag)
				end
			end
		else
			local fullName = friend.fullName or friend.name or "Unknown"
			local showRealmName = DB and DB:Get("showRealmName", false)

			-- Extract character and realm from fullName
			local n, r = BFL.SplitPlayerName(fullName)
			characterName = n or fullName
			if locationKind ~= "ruleset" then realmName = r or "" end

			if BFL.AreRegionalUniqueNamesEnabled() then
				name = fullName
			elseif showRealmName then
				name = fullName
			else
				local playerRealm = GetNormalizedRealmName()

				if r and r ~= playerRealm then
					name = n .. "*" -- Indicate cross-realm
				else
					name = n
				end
			end
		end

		-- Process battletag to be short version
		if battletag ~= "" then
			local hashIndex = string.find(battletag, "#")
			if hashIndex then
				battletag = string.sub(battletag, 1, hashIndex - 1)
			end
		end

		-- 2. Replace Tokens (case-insensitive)
		local result = format

		local usesNameFallback = HasTokenCaseInsensitive(format, "name")
		if
			nickname == ""
			and HasTokenCaseInsensitive(result, "nickname")
			and not HasTokenCaseInsensitive(result, "name")
		then
			nickname = name
			usesNameFallback = true
		end
		if
			battletag == ""
			and HasTokenCaseInsensitive(result, "battletag")
			and not HasTokenCaseInsensitive(result, "name")
		then
			battletag = name
			usesNameFallback = true
		end
		result = ReplaceTokenCaseInsensitive(result, "name", name)
		result = ReplaceTokenCaseInsensitive(result, "note", isStreamerMode and "" or note)
		result = ReplaceTokenCaseInsensitive(result, "nickname", nickname)
		result = ReplaceTokenCaseInsensitive(result, "battletag", battletag)

		if friend.type == "wow" then
			if usesNameFallback then
				characterName = ""
			elseif not HasTokenCaseInsensitive(format, "realm") then
				characterName = name
			end
		end
		-- Class coloring for %character% token (parity with FriendsList:GetDisplayName)
		local colorClassNames = BetterFriendlistDB and BetterFriendlistDB.colorClassNames
		if colorClassNames == nil then
			colorClassNames = true
		end
		local classColorStr = nil
		if colorClassNames and characterName ~= "" then
			local classColor = GetClassColorForFriend(friend)
			if classColor then
				classColorStr = BFL.ClassUtils:GetClassColorHex(friend)
			end
		end

		-- Decorate character name (faction icon, timerunning) before token replacement
		local decoratedChar = characterName
		if decoratedChar ~= "" then
			if not BFL:IsSecret(friend.timerunningSeasonID)
				and friend.timerunningSeasonID and TimerunningUtil and TimerunningUtil.AddSmallIcon
			then
				decoratedChar = TimerunningUtil.AddSmallIcon(decoratedChar)
			end
			if BetterFriendlistDB and BetterFriendlistDB.showFactionIcons then
				if friend.factionName == "Horde" then
					decoratedChar = "|TInterface\\FriendsFrame\\PlusManz-Horde:12:12:0:0|t" .. decoratedChar
				elseif friend.factionName == "Alliance" then
					decoratedChar = "|TInterface\\FriendsFrame\\PlusManz-Alliance:12:12:0:0|t" .. decoratedChar
				end
			end
		end

		if decoratedChar ~= "" and classColorStr then
			-- Handle wrapped pattern: (%character%) -> class-colored (CharName)
			local wrappedPattern = "%(%%[Cc][Hh][Aa][Rr][Aa][Cc][Tt][Ee][Rr]%%%)"
			local wrapStart, wrapEnd = result:find(wrappedPattern)
			if wrapStart then
				local wrappedReplacement = "|c" .. classColorStr .. "(" .. decoratedChar .. ")|r"
				result = result:sub(1, wrapStart - 1) .. wrappedReplacement .. result:sub(wrapEnd + 1)
				if HasTokenCaseInsensitive(result, "character") then
					local standaloneReplacement = "|c" .. classColorStr .. decoratedChar .. "|r"
					result = ReplaceTokenCaseInsensitive(result, "character", standaloneReplacement)
				end
			else
				local replacement = "|c" .. classColorStr .. decoratedChar .. "|r"
				result = ReplaceTokenCaseInsensitive(result, "character", replacement)
			end
		else
			-- No class coloring or empty character name
			if decoratedChar == "" then
				local wrappedPattern = "%(%%[Cc][Hh][Aa][Rr][Aa][Cc][Tt][Ee][Rr]%%%)"
				result = result:gsub(wrappedPattern, "")
			end
			result = ReplaceTokenCaseInsensitive(result, "character", decoratedChar)
		end

		local explicitRuleset = locationKind == "ruleset" and HasTokenCaseInsensitive(format, "ruleset")
		result = ReplaceTokenCaseInsensitive(result, "realm", explicitRuleset and "" or realmName)
		result = ReplaceTokenCaseInsensitive(result, "ruleset", locationKind == "ruleset" and realmName or "")
		-- Phase 22b: Unified tokens - info tokens in name format
		local level = not BFL:IsSecret(friend.level) and tonumber(friend.level)
		if level and BetterFriendlistDB and BetterFriendlistDB.hideMaxLevel and level == BFL.GetMaxLevel() then level = nil end
		result = ReplaceTokenCaseInsensitive(result, "level", level and level > 0 and tostring(level) or "")
		result = ReplaceTokenCaseInsensitive(result, "zone", friend.areaName or friend.area or "")
		result = ReplaceTokenCaseInsensitive(result, "class", friend.className or "")
		if format:find("%%[Gg][Aa][Mm][Ee]%%") then
			result = ReplaceTokenCaseInsensitive(result, "game", GetFriendGameName(friend))
		end
		result = ReplaceTokenCaseInsensitive(result, "status", "")
		result = ReplaceTokenCaseInsensitive(result, "lastonline", "")
		if format:find("%%[Aa][Cc][Tt][Ii][Vv][Ii][Tt][Yy]%%") then
			local activity = friend.type == "bnet" and not BFL:IsSecret(friend.connected) and friend.connected
				and not BFL.ShouldHideGameActivity(friend.friendLevel)
				and BFL.GetGameActivity(friend.gameAccountInfo)
			result = activity and ReplaceTokenCaseInsensitive(result, "activity", activity) or BFL.WithoutGameActivity(result)
		end

		-- 3. Cleanup
		result = result:gsub("%(%)", "")
		result = result:gsub("%[%]", "")
		if explicitRuleset then
			result = result:gsub(",%s*,", ","):gsub("^%s*,%s*", ""):gsub("%s*,%s*$", "")
		end
		result = result:match("^%s*(.-)%s*$")

		-- 4. Fallback
		if result == "" then
			return name
		end

		return result
	end

	-- Helper: Get colored level text
	local function GetColoredLevelText(level)
		if not level or level == 0 then
			return ""
		end

		local hideMaxLevel = BetterFriendlistDB and BetterFriendlistDB.hideMaxLevel
		local maxLevel = BFL.GetMaxLevel and BFL.GetMaxLevel() or 60

		if hideMaxLevel and level == maxLevel then
			return ""
		end

		return BFL.BrokerUtils.ColorLevelByDifficulty(level)
	end

	local function GetFooterHeight(settings)
		settings = settings or BetterFriendlistDB
		local showHints = settings and settings.brokerShowHints ~= false
		local height = showHints and FOOTER_HEIGHT or FOOTER_HEIGHT_NO_HINTS
		return height + BFL.BrokerUtils.GetFooterLineExtra(settings) * (showHints and 9 or 3)
	end

	local function FormatBrokerClickHint(settings)
		return C("ltblue", L("BROKER_HINT_LEFT_CLICK")) .. Broker:GetClickHint(settings)
	end

	local function ShowBrokerTagSearch()
		local key = "BFL_BROKER_TAG_SEARCH"
		if not StaticPopupDialogs[key] then
			local function Apply(text)
				text = text:match("^%s*(.-)%s*$")
				Broker.tagSearch = text ~= "" and text or nil
				Broker:ScheduleBrokerTextUpdate()
				Broker:ScheduleObservedTooltipRefresh()
			end
			StaticPopupDialogs[key] = {
				text = L("BROKER_TAG_SEARCH"), button1 = ACCEPT, button2 = CANCEL, hasEditBox = true,
				OnShow = function(frame)
					local editBox = frame.EditBox or frame.editBox
					editBox:SetMaxLetters(64)
					editBox:SetText(Broker.tagSearch or "")
					editBox:SetFocus()
					editBox:HighlightText()
				end,
				OnAccept = function(frame) Apply((frame.EditBox or frame.editBox):GetText()) end,
				EditBoxOnEnterPressed = function(editBox)
					Apply(editBox:GetText())
					editBox:GetParent():Hide()
				end,
				timeout = 0, whileDead = true, hideOnEscape = true,
			}
		end
		StaticPopup_Show(key)
	end

	local function RenderFixedFooter(footerFrame, sampleFriends, settings)
		settings = settings or BetterFriendlistDB
		-- Clear previous content (both own .content and cross-module .lines)
		if footerFrame.content then
			for _, region in ipairs(footerFrame.content) do
				region:Hide()
			end
		end
		if footerFrame.lines then
			for _, line in ipairs(footerFrame.lines) do
				line:Hide()
			end
		end
		footerFrame.content = footerFrame.content or {}
		local index = 0
		local contentWidth = 0

		local function NextRegion(create)
			index = index + 1
			local region = footerFrame.content[index]
			if not region then
				region = create()
				footerFrame.content[index] = region
			end
			region:Show()
			return region
		end

		local function AddLine(text, font, r, g, b)
			local fs = NextRegion(function()
				return footerFrame:CreateFontString(nil, "OVERLAY", font or "GameTooltipTextSmall")
			end)
			BFL.BrokerUtils.ApplyBrokerFontToFontString(fs, font == "GameTooltipText" and 0 or -2, settings)
			fs:SetText(text)
			fs:SetJustifyH("LEFT")
			fs:SetWordWrap(false)
			local width = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
			contentWidth = math.max(contentWidth, width)
			if r then
				fs:SetTextColor(r, g, b)
			end
			return fs
		end

		local function AddSeparator()
			local tex = NextRegion(function()
				return footerFrame:CreateTexture(nil, "ARTWORK")
			end)
			ApplyBrokerFooterSeparatorStyle(tex, settings)
			return tex
		end

		local extra = BFL.BrokerUtils.GetFooterLineExtra(settings)
		local yOffset = -5

		-- Separator
		local sep1 = AddSeparator()
		sep1:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
		sep1:SetPoint("TOPRIGHT", footerFrame, "TOPRIGHT", -10, yOffset)
		yOffset = yOffset - 5

		-- Total Online (filtered to match LDB text)
		local wowOnline, wowTotal, bnetOnline, bnetTotal
		if sampleFriends then
			wowOnline, wowTotal, bnetOnline, bnetTotal = GetPreviewFriendCounts(settings.quickFilter, sampleFriends)
		else
			wowOnline, wowTotal, bnetOnline, bnetTotal = GetFilteredFriendCounts()
		end
		local totalText = Broker:FormatFilterCount(settings.quickFilter, wowOnline + bnetOnline, wowTotal + bnetTotal, "BROKER_TOTAL_ONLINE")
		local totalLine = AddLine(totalText, "GameTooltipText", 1, 1, 1)
		totalLine:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
		totalLine:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
		yOffset = yOffset - 16 - extra

		-- Filter
		local currentFilter = settings and settings.quickFilter or "all"
		local QuickFilters = not sampleFriends and GetQuickFilters()
		local tags = not sampleFriends and BFL:GetModule("FriendTags")
		local tagsVisible = tags and tags:CanDisplayTags("broker")
		local filterText = L("FILTER_ALL")
		local filterIcon = "Interface\\AddOns\\BetterFriendlist\\Icons\\filter-all"
		local Registry = GetFilterSortRegistry()

		if QuickFilters then
			currentFilter = QuickFilters:GetFilter()
			filterText = QuickFilters:GetFilterText() or filterText
			local icons = QuickFilters:GetIcons()
			if icons and icons[currentFilter] then
				filterIcon = icons[currentFilter]
			end
		elseif sampleFriends and Registry then
			filterText = Registry:GetQuickFilterText(currentFilter) or filterText
			filterIcon = Registry:GetQuickFilterIcon(currentFilter) or filterIcon
		end
		if tagsVisible and Broker.tagSearch then
			filterText = filterText .. " · " .. Broker.tagSearch:gsub("|", "||")
		end

		local filterIconText = Registry and Registry:FormatIcon(filterIcon, 16) or string.format("|T%s:16:16:0:0|t", filterIcon)
		local filterDisplay = filterIconText .. " " .. C("ltyellow", filterText)
		local filterLine = AddLine(L("BROKER_FILTER_LABEL") .. filterDisplay, "GameTooltipText")
		filterLine:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
		filterLine:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
		local filterButton = footerFrame.tagFilterButton
		if tagsVisible and QuickFilters and BFL.CreateContextMenu then
			if not filterButton then
				filterButton = CreateFrame("Button", nil, footerFrame)
				filterButton:RegisterForClicks("LeftButtonUp")
				footerFrame.tagFilterButton = filterButton
			end
			filterButton:ClearAllPoints()
			filterButton:SetAllPoints(filterLine)
			filterButton:SetScript("OnEnter", function() filterLine:SetAlpha(0.8) end)
			filterButton:SetScript("OnLeave", function() filterLine:SetAlpha(1) end)
			filterButton:SetScript("OnClick", function(button)
				BFL.CreateContextMenu(button, function(_, root)
					QuickFilters:PopulateMenu(root)
					root:CreateButton(L("BROKER_TAG_SEARCH"), ShowBrokerTagSearch)
					root:CreateButton(L("FRIEND_TAGS_EDITOR_TITLE"), function() tags:OpenSettings() end)
				end)
				footerFrame:GetParent().bflBrokerFilterOpen = true
			end)
			filterLine:SetAlpha(1)
			filterButton:Show()
		elseif filterButton then
			filterButton:Hide()
		end
		yOffset = yOffset - 18 - extra

		-- Sort
		local primarySort = settings and settings.primarySort or "status"
		local secondarySort = settings and settings.secondarySort or "name"
		local function GetSortDisplay(mode)
			if Registry then
				local name = Registry:GetSorterText(mode)
				local icon = Registry:GetSorterIcon(mode)
				return Registry:FormatIcon(icon, 14) .. " " .. name
			end
			return mode
		end

		local sortText = GetSortDisplay(primarySort)
		if secondarySort and secondarySort ~= primarySort and secondarySort ~= "none" then
			sortText = sortText .. " > " .. GetSortDisplay(secondarySort)
		end

		if Registry and settings and settings.enableTertiarySort == true then
			local tertiarySort = Registry:NormalizeTertiarySorterId(settings.tertiarySort, primarySort, secondarySort)
			if tertiarySort ~= "none" then
				sortText = sortText .. " > " .. GetSortDisplay(tertiarySort)
			end
		end

		local sortLine = AddLine(L("BROKER_SORT_LABEL") .. C("ltyellow", sortText), "GameTooltipText")
		sortLine:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
		sortLine:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
		yOffset = yOffset - 18 - extra

		-- Hints (conditionally shown based on brokerShowHints setting)
		local showHints = settings and settings.brokerShowHints ~= false
		if showHints then
			-- Separator
			local sep2 = AddSeparator()
			sep2:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			sep2:SetPoint("TOPRIGHT", footerFrame, "TOPRIGHT", -10, yOffset)
			yOffset = yOffset - 5

			-- Hints 1
			local hint1 = AddLine(C("ltgray", L("BROKER_HINT_FRIEND_ACTIONS")), "GameTooltipTextSmall")
			hint1:SetPoint("TOP", footerFrame, "TOP", 0, yOffset)
			yOffset = yOffset - 14 - extra

			local hint2 = AddLine(
				C("ltblue", L("BROKER_HINT_CLICK_WHISPER"))
					.. L("BROKER_HINT_WHISPER")
					.. C("ltblue", L("BROKER_HINT_RIGHT_CLICK_MENU"))
					.. L("BROKER_HINT_CONTEXT_MENU"),
				"GameTooltipTextSmall"
			)
			hint2:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			hint2:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
			yOffset = yOffset - 14 - extra

			local hint3 = AddLine(
				C("ltblue", L("BROKER_HINT_ALT_CLICK"))
					.. L("BROKER_HINT_INVITE")
					.. C("ltblue", L("BROKER_HINT_SHIFT_CLICK"))
					.. L("BROKER_HINT_COPY"),
				"GameTooltipTextSmall"
			)
			hint3:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			hint3:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
			yOffset = yOffset - 14 - extra

			-- Separator
			local sep3 = AddSeparator()
			sep3:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			sep3:SetPoint("TOPRIGHT", footerFrame, "TOPRIGHT", -10, yOffset)
			yOffset = yOffset - 5

			-- Hints 2
			local hint4 = AddLine(C("ltgray", L("BROKER_HINT_ICON_ACTIONS")), "GameTooltipTextSmall")
			hint4:SetPoint("TOP", footerFrame, "TOP", 0, yOffset)
			yOffset = yOffset - 14 - extra

			local hint5 = AddLine(FormatBrokerClickHint(settings), "GameTooltipTextSmall")
			hint5:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			hint5:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
			yOffset = yOffset - 14 - extra

			local hint6 = AddLine(
				C("ltblue", L("BROKER_HINT_RIGHT_CLICK"))
					.. L("BROKER_HINT_SETTINGS")
					.. C("ltblue", L("BROKER_HINT_MIDDLE_CLICK"))
					.. L("BROKER_HINT_CYCLE_FILTER"),
				"GameTooltipTextSmall"
			)
			hint6:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			hint6:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
			yOffset = yOffset - 14 - extra
		end
		return math.ceil(contentWidth) + 20
	end

	-- Wrapper: SetupTooltipAutoHide with module-specific upvalues (detailTooltip, LQT)
	local function SetupTooltipAutoHide(tt, anchorFrame)
		BFL.BrokerUtils.SetupTooltipAutoHide(tt, anchorFrame, LQT, function() return viewState.detailTooltip end, function()
			if not tt.bflBrokerFilterOpen then return false end
			if BFL.BrokerUtils.IsMenuOpen() then return true end
			tt.bflBrokerFilterOpen = nil
			if tt.bflBrokerFilterDirty then
				tt.bflBrokerFilterDirty = nil
				Broker:ScheduleObservedTooltipRefresh()
			end
			return false
		end)
	end

	local function TooltipCleanup(tt)
		if not tt then return end
		tt.bflBrokerFilterOpen, tt.bflBrokerFilterDirty = nil, nil

		ReleaseDetailTooltip()
		RemoveElvUISkin(tt)
		BFL.BrokerUtils.ClearActiveBrokerTooltip(tt)
		if viewState.tooltip == tt then
			viewState.tooltip = nil
			brokerTooltipEventGate.active = false
			Broker:SetObservingInviteGroups(false)
		end
		BFL.BrokerUtils.ScheduleBrokerTooltipRelease(LQT, tt)
		BFL.BrokerUtils.RestoreBrokerTooltipLayout(tt)
	end

	local function AnchorLiveTooltip(tt, anchorFrame)
		tt:SmartAnchorTo(anchorFrame)
		tt.anchorFrame = anchorFrame
		SetupTooltipAutoHide(tt, anchorFrame)
		tt:SetFrameStrata("HIGH")
	end

	local function ActivateLiveTooltip(tt, observeInviteGroups)
		BFL.BrokerUtils.SetActiveBrokerTooltip(tt, LQT, function() return viewState.detailTooltip end)
		brokerTooltipEventGate.active = true
		Broker:SetObservingInviteGroups(observeInviteGroups)
	end

	local function SetBrokerTagCell(row, index, lineTags, comparison, columns, tagSettings)
		local chips = BFL:GetModule("TagChips")
		if not chips or not LQT.CreateCellProvider or #lineTags == 0 then return end
		if not tagCellProvider then
			local provider = LQT:CreateCellProvider()
			local cell, base = provider.newCellPrototype, provider.baseCellPrototype
			function cell:GetSize()
				if self.tagWidth then return self.tagWidth, self.tagHeight end
				return base.GetSize(self)
			end
			function cell:GetContentHeight()
				return self.tagHeight or base.GetContentHeight(self)
			end
			function cell:OnRelease()
				if self.tagHolder then self.tagHolder:Hide() end
				self.tagWidth, self.tagHeight = nil, nil
				base.OnRelease(self)
			end
			tagCellProvider = provider.newCellProvider
		end
		local cell = row:GetCell(index, tagCellProvider)
		BFL.BrokerUtils.SizeSettingsComparisonCell(cell, comparison, columns, false)
		local width = cell:GetMaxWidth() or 150
		local holder = cell.tagHolder
		if not holder then
			holder = CreateFrame("Frame", nil, cell)
			holder:SetPoint("LEFT", cell, "LEFT", 4, 0)
			cell.tagHolder = holder
		end
		local height = chips:LayoutCellTags(lineTags, width - 8, true, holder, 0, 0, tagSettings)
		holder:SetSize(width - 8, math.max(1, height))
		holder:SetShown(height > 0)
		cell.tagWidth = width
		cell.tagHeight = height + 2
		cell:OnContentChanged()
	end

	local function GetBrokerTagGroupHeader(group, style)
		local profile = group.tagProfile
		if not profile or style == "standard" then return group.name end
		local name = group.name
		if style == "chip" and profile.iconType ~= "none" then
			local atlas = profile.atlas or (profile.iconType == "atlas" and profile.iconValue)
			local texture = profile.texture or profile.icon or (profile.iconType == "texture" and profile.iconValue)
			local icon = BFL.GetAtlasOrTextureMarkup and BFL.GetAtlasOrTextureMarkup(atlas, texture, 13, 13)
			if icon and icon ~= "" then name = icon .. " " .. name end
		end
		local color = profile.color
		if color then
			name = string.format("|cff%02x%02x%02x%s|r", math.floor(color.r * 255), math.floor(color.g * 255), math.floor(color.b * 255), name)
		end
		return name
	end

	-- Keep collection and sorting outside the protected renderer. WoW limits
	-- every Lua closure, including xpcall callbacks, to 60 upvalues.
	local function BuildBrokerRoster(sample, settings, friendTags)
		local Groups = not sample and GetGroups()
		local roster = not sample and GetFriendsList()
		local groupsData, tagGroupIds
		if Groups and not viewState.previewData then
			groupsData, tagGroupIds = Groups:GetDisplayGroups("broker")
		else
			groupsData = sample and sample.groups or Groups and Groups:GetAll() or {}
		end
		local orderedGroups, groupRank
		if Groups then orderedGroups, groupRank = Groups:GetDisplayOrder(groupsData, "broker") end
		local groupHeaderStyle = tagGroupIds and next(tagGroupIds)
			and friendTags:GetSetting("dynamicTagGroupHeaderStyle", "standard")
		-- Check if mobile should be treated as offline
		local treatMobileAsOffline = settings and settings.treatMobileAsOffline

		-- Initialize group counts and buckets
		local groupCounts = {}
		local groupedFriends = {}

		for groupId, groupData in pairs(groupsData) do
			groupCounts[groupId] = { total = 0, online = 0 }
			groupedFriends[groupId] = {}
		end
		if not groupCounts["nogroup"] then
			groupCounts["nogroup"] = { total = 0, online = 0 }
			groupedFriends["nogroup"] = {}
		end

		local DB = GetDB()
		local context = roster and DB and Groups and roster:CreateDisplayGroupContext(DB, groupsData, tagGroupIds, groupRank, true)
		local smartGroups = context and context.smartGroups
		local observeInviteGroups = context and context.smartUsesInviteState
		local groupIds, assignedGroups = {}, {}
		local filterMode = settings and settings.quickFilter or "all"
		local filterRegistry = GetFilterSortRegistry()
		if filterRegistry then filterMode = filterRegistry:NormalizeQuickFilterId(filterMode) end
		local showOffline = filterMode == "offline"
		local keepOfflineWoW = filterMode == "wow"
		local inviteFilter = filterMode == "invitable"
		local inviteState = inviteFilter or (filterRegistry and filterRegistry.QuickFilterUsesInviteState
			and filterRegistry:QuickFilterUsesInviteState(filterMode))
		local custom = filterRegistry and filterRegistry:GetCustomQuickFilterPlan(filterMode)

		local function ProcessFriend(friend, liveBNet)
			local isOnline
			if inviteFilter then
				-- An account can belong to several groups. Choose the visible
				-- login once, before grouping, without touching saved preferences.
				local selected
				isOnline, selected = filterRegistry:EvaluateQuickFilter(filterMode, friend)
				if selected and liveBNet then
					ApplyGameAccountToFriend(friend, selected)
				end
			elseif (inviteState or smartGroups or treatMobileAsOffline) and liveBNet then
				isOnline = friend.connected
			else
				isOnline = IsPreviewFriendOnline(friend, treatMobileAsOffline)
			end
			if context then
				roster:CollectDisplayGroups(friend, context, groupIds, assignedGroups)
			else
				groupIds[1] = friend.type == "bnet" and friend.isFavorite and groupsData.favorites and "favorites" or "nogroup"
			end
			for _, groupId in ipairs(groupIds) do
				local counts = groupCounts[groupId]
				counts.total = counts.total + 1
				if isOnline then counts.online = counts.online + 1 end
				-- A custom condition can explicitly match offline friends.
				if custom or isOnline ~= showOffline or (keepOfflineWoW and friend.type == "wow") then
					table.insert(groupedFriends[groupId], friend)
				end
			end
		end

		if sample then
			for _, friend in ipairs(sample.friends) do
				ProcessFriend(friend)
			end
		elseif viewState.previewData and viewState.previewData.friends then
			for _, friend in ipairs(viewState.previewData.friends) do
				ProcessFriend(friend)
			end
		else
			-- Smart membership never changes the active filter or the row's click target.
			local needInvite = inviteState or observeInviteGroups
			local needAccounts = needInvite or (custom and custom.usesGameAccounts)
				or (context and context.smartUsesGameAccounts)
			-- Collect BNet Friends (ALL)
			if BNConnected() and (not BFL.IsBattleNetFriendsListEnabled or BFL.IsBattleNetFriendsListEnabled()) then
				local numBNetTotal = BNGetNumFriends()
				local friendTagsEnabled = BFL.AreBattleNetFriendTagsEnabled and BFL.AreBattleNetFriendTagsEnabled()
				for i = 1, numBNetTotal do
					local accountInfo, identity = GetBrokerBNetFriend(i, needInvite)
					if accountInfo then
						local gameInfo = accountInfo.gameAccountInfo or {}
						local isOnline = gameInfo.isOnline or false
						local client = gameInfo.clientProgram or "App"

						local isMobile = (client == "BSAp")
						if treatMobileAsOffline and isMobile and not inviteFilter then
							isOnline = false
						end

						local friendUID = GetBrokerBNetUID(accountInfo)

						local friend = {
							id = friendUID,
							uid = smartGroups and friendUID or nil,
							bnetAccountID = accountInfo.bnetAccountID,
							bflFriendAction = identity,
							battleTag = accountInfo.battleTag,
							type = "bnet",
							accountName = accountInfo.accountName,
							titleCustomName = GetTitleFriendCustomName(accountInfo),
							isAFK = accountInfo.isAFK,
							isDND = accountInfo.isDND,
							broadcast = accountInfo.customMessage or "",
							broadcastTime = accountInfo.customMessageTime,
							note = BFL.FriendNotes.GetBNetDisplayNote(accountInfo),
							connected = isOnline,
							isFavorite = accountInfo.isFavorite,
							lastOnlineTime = (custom or smartGroups) and accountInfo.lastOnlineTime,
							friendLevel = accountInfo.friendLevel,
							friendTags = friendTagsEnabled and CopyFriendTags(accountInfo.friendTags) or nil,
							accountInfo = accountInfo,
							index = i,
						}

						ApplyGameAccountToFriend(friend, gameInfo)

						if (needAccounts or not isOnline) and gameInfo.isOnline then
							ReadFilterAccounts(friend, needInvite, not isOnline and gameInfo, smartGroups)
						elseif isOnline and C_BattleNet and C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendGameAccountInfo then
							local numGameAccounts = C_BattleNet.GetFriendNumGameAccounts(i) or 0
							if numGameAccounts > 1 then
								local gameAccounts = {}
								for accountIndex = 1, numGameAccounts do
									local gameAccountInfo = C_BattleNet.GetFriendGameAccountInfo(i, accountIndex)
									if
										gameAccountInfo
										and gameAccountInfo.clientProgram ~= "App"
										and gameAccountInfo.clientProgram ~= "CLNT"
										and gameAccountInfo.clientProgram ~= "BSAp"
									then
										gameAccounts[#gameAccounts + 1] = gameAccountInfo
									end
								end

								friend.gameAccounts = gameAccounts
								friend.numGameAccounts = #gameAccounts
							else
								friend.numGameAccounts = numGameAccounts
							end
						else
							friend.numGameAccounts = isOnline and 1 or 0
						end

						if friend.gameAccounts and roster and roster.GetPreferredGameAccountID then
							local prefID = roster:GetPreferredGameAccountID(friendUID)
							if prefID then
								for _, account in ipairs(friend.gameAccounts) do
									if BFL.CanShowGameAccount(account) and not BFL:IsSecret(account.gameAccountID)
										and account.gameAccountID == prefID then
										ApplyGameAccountToFriend(friend, account)
										friend.hasPreferredAccountOverride = true
										break
									end
								end
							end
						end
						if IsForeverFilter(filterMode) and not friend.gameAccounts and not needAccounts and isOnline then
							friend.gameAccounts = GetBNetFilterGameAccounts(i)
						end

						ProcessFriend(friend, true)
					end
				end
			end

			-- Collect WoW Friends (ALL)
			local numWoWFriends = (BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0)
			for i = 1, numWoWFriends do
				local friendInfo = BFL.GetWoWFriendInfoByIndex(i)
				if friendInfo then
					local fullName = friendInfo.name or ""
					local name, realm
					if BFL.SplitPlayerName then
						name, realm = BFL.SplitPlayerName(fullName)
					else
						name, realm = strsplit("-", fullName, 2)
					end
					local normalizedName = BFL:NormalizeWoWFriendName(fullName)
					local friendUID = normalizedName and ("wow_" .. normalizedName) or ("wow_" .. fullName)

					local friend = {
						id = friendUID,
						uid = smartGroups and friendUID or nil,
						type = "wow",
						accountName = name,
						name = fullName,
						characterName = name,
						fullName = fullName,
						guid = friendInfo.guid,
						level = friendInfo.level or 0,
						className = friendInfo.className or "UNKNOWN",
						classID = friendInfo.classID,
						client = "WoW",
						area = friendInfo.area or "",
						realmName = realm or ((not BFL.AreRegionalUniqueNamesEnabled
							or not BFL.AreRegionalUniqueNamesEnabled()) and GetRealmName() or nil),
						factionName = UnitFactionGroup("player"),
						guildName = GetGuildInfo(fullName) or "",
						isAFK = friendInfo.afk,
						isDND = friendInfo.dnd,
						note = friendInfo.notes or "",
						connected = friendInfo.connected,
						index = i,
					}

					ProcessFriend(friend)
				end
			end
		end

		-- Apply the roster filter and the shared tag selections.
		local currentFilter, Registry = filterMode, filterRegistry
		local resolvedFilter = Registry and Registry.ResolveQuickFilter and Registry:ResolveQuickFilter(currentFilter, true)
		local useRegistryFilter = resolvedFilter
			and (resolvedFilter.isCustom or currentFilter == "hideafk" or currentFilter == "retail" or currentFilter == "ingame"
				or currentFilter == "bnet" or IsForeverFilter(currentFilter) or IsWoWRosterFilter(currentFilter))
		local tagFilter = not sample and not viewState.previewData and GetBrokerTagFilter()
		if (currentFilter ~= "all" and not inviteFilter) or tagFilter then
			for groupId, groupFriends in pairs(groupedFriends) do
				local filteredFriends = {}
				for _, friend in ipairs(groupFriends) do
					local include = false

					if inviteFilter then
						-- ProcessFriend already applied the live invitation predicate.
						include = true
					elseif useRegistryFilter and Registry and Registry.EvaluateQuickFilter then
						include = Registry:EvaluateQuickFilter(currentFilter, friend)
					elseif currentFilter == "all" or currentFilter == "online" then
						include = true
					elseif currentFilter == "offline" then
						include = true
					elseif currentFilter == "wowonline" then
						include = friend.connected and (friend.type == "wow" or friend.client == BNET_CLIENT_WOW)
					elseif currentFilter == "wow" then
						include = (friend.type == "wow" or friend.client == "WoW")
					elseif currentFilter == "bnet" then
						include = friend.type == "bnet"
					elseif currentFilter == "hideafk" then
						include = not (friend.isAFK or friend.isDND)
					elseif currentFilter == "retail" then
						include = (friend.client == "WoW" or friend.type == "wow")
					elseif currentFilter == "ingame" then
						if friend.type == "wow" then
							include = friend.connected
						elseif friend.type == "bnet" then
							local client = friend.client
							include = friend.connected and client ~= "" and client ~= "App" and client ~= "BSAp"
						end
					end

					if include and (not tagFilter or tagFilter(friend)) then
						table.insert(filteredFriends, friend)
					end
				end
				groupedFriends[groupId] = filteredFriends
			end
		end

		-- Apply current sort mode
		local primarySort = settings and settings.primarySort or "status"
		local secondarySort = settings and settings.secondarySort or "name"

		local compareFriends = GetRosterComparator(settings)
		local SortRegistry = GetFilterSortRegistry()
		local function CompareFallback(a, b)
			if SortRegistry and SortRegistry.CompareFriends then
				local tertiary = settings and settings.enableTertiarySort == true and settings.tertiarySort
				return SortRegistry:CompareFriends(a, b, primarySort, secondarySort, tertiary)
			end

			local function CompareByMode(mode, a, b)
				if mode == "name" then
					local nameA = GetFriendDisplayName(a)
					local nameB = GetFriendDisplayName(b)
					if (nameA or ""):lower() ~= (nameB or ""):lower() then
						return (nameA or ""):lower() < (nameB or ""):lower()
					end
				elseif mode == "level" then
					local levelA = a.level or 0
					local levelB = b.level or 0
					if levelA ~= levelB then
						return levelA > levelB
					end
				elseif mode == "zone" then
					local zoneA = a.area or ""
					local zoneB = b.area or ""
					if zoneA:lower() ~= zoneB:lower() then
						return zoneA:lower() < zoneB:lower()
					end
				elseif mode == "game" then
					local function GetGamePriority(friend)
						if friend.client == "WoW" or friend.type == "wow" then
							return 0
						end
						if friend.client == "App" or friend.client == "BSAp" then
							return 2
						end
						return 1
					end
					local priorityA = GetGamePriority(a)
					local priorityB = GetGamePriority(b)
					if priorityA ~= priorityB then
						return priorityA < priorityB
					end
				elseif mode == "status" then
					local function GetStatusPriority(friend)
						if friend.isDND then
							return 1
						end
						if friend.isAFK or friend.isMobile then
							return 2
						end
						return 0
					end
					local priorityA = GetStatusPriority(a)
					local priorityB = GetStatusPriority(b)
					if priorityA ~= priorityB then
						return priorityA < priorityB
					end
				elseif mode == "faction" then
					local factionA = a.factionName or ""
					local factionB = b.factionName or ""
					if factionA ~= factionB then
						return factionA < factionB
					end
				elseif mode == "guild" then
					local guildA = a.guildName or ""
					local guildB = b.guildName or ""
					if guildA ~= guildB then
						return guildA < guildB
					end
				elseif mode == "class" then
					local classA = a.className or ""
					local classB = b.className or ""
					if classA ~= classB then
						return classA < classB
					end
				elseif mode == "realm" then
					local realmA = GetDisplayLocation(a, true)
					local realmB = GetDisplayLocation(b, true)
					if realmA ~= realmB then
						return realmA < realmB
					end
				end
				return nil
			end

			local primaryResult = CompareByMode(primarySort, a, b)
			if primaryResult ~= nil then
				return primaryResult
			end

			if secondarySort and secondarySort ~= primarySort and secondarySort ~= "none" then
				local secondaryResult = CompareByMode(secondarySort, a, b)
				if secondaryResult ~= nil then
					return secondaryResult
				end
			end

			return CompareByMode("name", a, b)
		end

		-- Sort each group
		for _, groupFriends in pairs(groupedFriends) do
			table.sort(groupFriends, compareFriends or CompareFallback)
		end

		return {
			groups = Groups, roster = roster, groupsData = groupsData, groupHeaderStyle = groupHeaderStyle,
			orderedGroups = orderedGroups, groupedFriends = groupedFriends, groupCounts = groupCounts,
			observeInviteGroups = observeInviteGroups, inviteFilter = inviteFilter,
			hideOffline = smartGroups and settings.hideEmptyGroups and not filterRegistry:KeepsOfflineGroupMatches(filterMode),
			filteredCount = inviteState or custom or showOffline,
			filteredEmpty = showOffline or keepOfflineWoW or tagFilter or inviteState or custom,
		}
	end

	local function CreateLibQTipTooltip(anchorFrame, sample)
		if not sample and BetterFriendlistDB and BetterFriendlistDB.brokerTooltipMode == "basic" then
			return RenderBasicQTipTooltip(anchorFrame)
		end
		local settings = sample and sample.settings or BetterFriendlistDB
		local comparison = sample and sample.comparison
		local friendTags = BFL:GetModule("FriendTags")
		local tagChips = BFL:GetModule("TagChips")
		local sampleTagSettings = sample and friendTags and (sample.tagSettings or friendTags:GetSettings())
		local showTags = friendTags and friendTags:CanDisplayTags("broker", nil, sample and settings.streamerModeActive, sampleTagSettings)
		local tagRenderer = { settingsSample = sample ~= nil, settingsSampleTagSettings = sampleTagSettings,
			settingsSampleStreamerMode = sample and settings.streamerModeActive }
		local function AddSeparator(tt)
			local color = BFL.BrokerUtils.GetBrokerSeparatorColor(settings)
			return AddTooltipSeparator(tt, color.r, color.g, color.b, color.a)
		end
		if not LQT then
			return nil
		end

		-- Dismiss any other BFL broker tooltip (prevents overlap when hovering between plugins)
		if not sample then
			BFL.BrokerUtils.DismissActiveBrokerTooltip()
		end

		-- Define available columns and their default visibility
		local columns = {
			{ key = "Nickname", label = L("BROKER_COLUMN_NICKNAME"), align = "LEFT", default = false },
			{ key = "Name", label = L("BROKER_COLUMN_NAME"), align = "LEFT", default = true },
			{ key = "Status", label = L("BROKER_COLUMN_STATUS"), align = "CENTER", default = false },
			{ key = "Level", label = L("BROKER_COLUMN_LEVEL"), align = "CENTER", default = true },
			{ key = "Character", label = L("BROKER_COLUMN_CHARACTER"), align = "LEFT", default = true },
			{ key = "Game", label = L("BROKER_COLUMN_GAME"), align = "LEFT", default = true },
			{ key = "Zone", label = L("BROKER_COLUMN_ZONE"), align = "LEFT", default = true },
			{ key = "Realm", label = L(BFL.IsForever and "BROKER_COLUMN_RULESET" or "BROKER_COLUMN_REALM"), align = "LEFT", default = true },
			{ key = "Notes", label = L("BROKER_COLUMN_NOTES"), align = "LEFT", default = true },
			{ key = "Tags", label = L("FRIEND_TAGS_SETTINGS_TAG_LIST"), align = "LEFT", default = true },
		}

		-- Get user-defined column order from DB
		local columnOrder = settings and settings.brokerColumnOrder
		local function IsColumnVisible(col)
			if col.key == "Tags" and not showTags then return false end
			if comparison and not comparison.columns[col.key] then return false end
			local settingKey = "brokerShowCol" .. col.key
			local visible = settings and settings[settingKey]
			if visible == nil then
				visible = col.default
			end
			return visible ~= false
		end

		local activeColumns = BFL.BrokerUtils.CollectVisibleColumns(columns, columnOrder, IsColumnVisible)

		if #activeColumns == 0 then
			table.insert(activeColumns, columns[2]) -- Fallback: Name column
		end

		local hasStatusColumn, tagColumn = false, nil
		for index, col in ipairs(activeColumns) do
			if col.key == "Status" then
				hasStatusColumn = true
			elseif col.key == "Tags" then
				tagColumn = index
			end
		end

		-- Build Acquire arguments
		local numColumns = #activeColumns
		local alignArgs = {}
		for _, col in ipairs(activeColumns) do
			table.insert(alignArgs, col.align)
		end

		local tt = sample
			and BFL.BrokerUtils.AcquireSettingsTooltip(anchorFrame, (sample.tooltipKey or "BetterFriendlistSettingsBrokerSample"), sample, numColumns, alignArgs)
			or LQT:AcquireTooltip(tooltipKey, numColumns, unpack(alignArgs))
		if not tt then
			return nil
		end

		if not sample then BFL.BrokerUtils.BindBrokerTooltipCleanup(tt, TooltipCleanup) end

		local observeInviteGroups
		local status, err = xpcall(function()
			tt:Clear()
			if not sample then AnchorLiveTooltip(tt, anchorFrame) end

			-- ElvUI Skin: Apply ElvUI template (hides NineSlice, applies ElvUI backdrop)
			ApplyElvUISkin(tt)

			local footerHeight = comparison and 0 or GetFooterHeight(settings)
			BFL.BrokerUtils.AnchorFixedFooter(tt, footerHeight)

			-- Render Footer Content
			local footerWidth = footerHeight > 0 and RenderFixedFooter(tt.footerFrame, sample and sample.friends, settings) or 0

			tt:SetMaxHeight(MAX_TOOLTIP_HEIGHT)
			tt:UpdateLayout()

			-- Header
			local headerRow = tt:AddHeadingRow()
			local headerCell = headerRow:GetCell(1)
			headerCell:SetColSpan(numColumns)
			BFL.BrokerUtils.SizeSettingsComparisonCell(headerCell, comparison, numColumns, true)
			headerCell:SetFontObject(BetterFriendlistFontNormalLarge)
			headerCell:SetJustifyH("LEFT")
			headerCell:SetText(C("dkyellow", L("BROKER_TITLE")))
			AddSeparator(tt)

			if comparison and comparison.hints then
				if settings.brokerShowHints ~= false then
					BFL.BrokerUtils.AddSettingsComparisonRow(tt, comparison, { FormatBrokerClickHint(settings) })
				end
				BFL.BrokerUtils.ApplyBrokerFontToTooltip(tt, nil, settings)
				tt:UpdateLayout()
				tt:Show()
				return
			end

			-- Column Headers
			local headerCells = {}
			for _, col in ipairs(activeColumns) do
				table.insert(headerCells, C("ltyellow", col.label))
			end
			BFL.BrokerUtils.AddSettingsComparisonRow(tt, comparison, headerCells)
			AddSeparator(tt)

			local data = BuildBrokerRoster(sample, settings, friendTags)
			observeInviteGroups = data.observeInviteGroups
			local Groups, roster, inviteFilter = data.groups, data.roster, data.inviteFilter
			local orderedGroups, groupHeaderStyle = data.orderedGroups, data.groupHeaderStyle
			local groupsData, groupedFriends, groupCounts = data.groupsData, data.groupedFriends, data.groupCounts
			local displayedCount = 0
			local displayedGroupCount = 0
			local rowIconSize = BFL.BrokerUtils.GetBrokerRowIconSize(settings)

			-- Helper to render a friend row
			local rulesetDimmedCells = {}
			local function RenderFriendRow(friend, indentation, groupId)
				local afk, dnd = GetBrokerStatus(friend)
				local statusIcon = GetStatusIcon(afk, dnd, friend.isMobile)
				local showClassIcons = settings and settings.brokerShowClassIcons
				local classIcon = showClassIcons and GetClassIconForFriend(friend, rowIconSize) or ""
				if classIcon ~= "" then
					classIcon = classIcon .. " "
				end

				local factionIcon = ""
				if settings and settings.showFactionIcons then
					if friend.client == "WoW" or friend.type == "wow" then
						factionIcon = GetFactionIcon(friend.factionName, rowIconSize)
					end
				end

				-- Color Logic (Parity with FriendsList)
				local playerFactionGroup = UnitFactionGroup("player")
				local grayOtherFaction = settings and settings.grayOtherFaction
				local colorClassNames = settings and settings.colorClassNames
				if colorClassNames == nil then
					colorClassNames = true
				end

				local isOppositeFaction = friend.factionName
					and friend.factionName ~= playerFactionGroup
					and friend.factionName ~= ""
				local grayRuleset
				if BFL.IsForever and settings and settings.grayOtherRuleset then
					local registry = GetFilterSortRegistry()
					grayRuleset = registry and registry:IsOtherForeverRuleset(friend, friend.gameAccountInfo, sample and "PVP" or nil)
				end
				local shouldGray = grayRuleset or (grayOtherFaction and isOppositeFaction)

				-- Read fontColorFriendName from settings as fallback color
				local fontColorName = settings and settings.fontColorFriendName
				local defaultNameColor = "|cffffffff"
				if fontColorName and fontColorName.r and fontColorName.g and fontColorName.b then
					defaultNameColor = string.format(
						"|cff%02x%02x%02x",
						fontColorName.r * 255,
						fontColorName.g * 255,
						fontColorName.b * 255
					)
				end

				local nameColor = defaultNameColor
				if shouldGray then
					nameColor = "|cff808080"
				elseif friend.type == "bnet" then
					nameColor = defaultNameColor
				elseif friend.type == "wow" then
					if colorClassNames then
						local classColor = GetClassColorForFriend(friend)
						nameColor =
							string.format("|cff%02x%02x%02x", classColor.r * 255, classColor.g * 255, classColor.b * 255)
					else
						nameColor = defaultNameColor
					end
				end

				local cellValues = {}
				for _, col in ipairs(activeColumns) do
					local val = ""
					if col.key == "Nickname" then
						local nick = GetBrokerNickname(friend)
						if nick ~= "" then
							val = shouldGray and BFL.FormatDimmedFriendText(nick)
								or ApplyBrokerColumnColor(nick, "brokerNicknameColor", settings)
							if val == nick then
								val = defaultNameColor .. nick .. "|r"
							end
						end
					elseif col.key == "Name" then
						local statusPrefix = hasStatusColumn and "" or (statusIcon .. " ")
						local displayName = GetFriendDisplayName(friend)
						local nameText = shouldGray and BFL.FormatDimmedFriendText(displayName) or (nameColor .. displayName .. "|r")
						val = indentation .. statusPrefix .. nameText
					elseif col.key == "Status" then
						val = statusIcon
					elseif col.key == "Level" then
						val = GetColoredLevelText(friend.level)
					elseif col.key == "Character" then
						if friend.characterName and friend.characterName ~= "" then
							local displayCharName = friend.characterName
							if friend.timerunningSeasonID and TimerunningUtil and TimerunningUtil.AddSmallIcon then
								displayCharName = TimerunningUtil.AddSmallIcon(displayCharName)
							end
							if factionIcon ~= "" then
								displayCharName = factionIcon .. " " .. displayCharName
							end
							if classIcon ~= "" then
								displayCharName = classIcon .. displayCharName
							end

							if shouldGray then
								val = BFL.FormatDimmedFriendText(displayCharName)
							elseif GetBrokerColumnColor("brokerCharacterColor", settings) then
								val = ApplyBrokerColumnColor(displayCharName, "brokerCharacterColor", settings)
							elseif colorClassNames then
								val = ClassColorText(friend, displayCharName)
							else
								val = ApplyBrokerColumnColor(displayCharName, "brokerCharacterColor", settings)
							end
						else
							val = ""
						end
					elseif col.key == "Game" then
						val = GetFriendGameDisplay(friend, 14)
					elseif col.key == "Zone" then
						val = ApplyBrokerColumnColor(friend.area or "", "brokerZoneColor", settings)
					elseif col.key == "Realm" then
						val = ApplyBrokerColumnColor(GetDisplayLocation(friend), "brokerRealmColor", settings)
					elseif col.key == "Notes" then
						local private = (sample and settings.streamerModeActive) or (BFL.StreamerMode and BFL.StreamerMode:IsActive())
						val = ApplyBrokerColumnColor(not private and friend.note or "", "brokerNotesColor", settings)
					end
					table.insert(cellValues, val)
				end

				local row = BFL.BrokerUtils.AddSettingsComparisonRow(tt, comparison, cellValues)
				if shouldGray then
					for index, column in ipairs(activeColumns) do
						if column.key == "Name" or column.key == "Character" or column.key == "Nickname" then
							rulesetDimmedCells[#rulesetDimmedCells + 1] = row:GetCell(index)
						end
					end
				end
				if tagColumn and tagChips then
					local tags = tagChips:GetVisibleRowTags(friend, tagRenderer, groupId, "broker")
					SetBrokerTagCell(row, tagColumn, tags, comparison, numColumns, sampleTagSettings)
				end

				row:SetColor(0, 0, 0, 0)
				if sample then
					return row
				end

				row:SetScript("OnEnter", function()
					row:SetColor(0.2, 0.4, 0.6, 0.3)
					if CreateDetailTooltip then
						CreateDetailTooltip(row, friend)
					end
				end)
				row:SetScript("OnLeave", function()
					row:SetColor(0, 0, 0, 0)
					if ReleaseDetailTooltip then
						ReleaseDetailTooltip()
					end
				end)

				row:SetScript("OnMouseDown", function(frame, button)
					frame.bflLastMouseButton = button
					frame.bflPressedFriend = friend
				end)
				row:SetScript("OnMouseUp", function(frame, button)
					if not viewState.previewData and frame.bflPressedFriend == friend then
						OnFriendLineClick(frame, friend, button, inviteFilter)
					end
					frame.bflLastMouseButton = nil
					frame.bflPressedFriend = nil
				end)

				local nativeMenu = not viewState.previewData and BFL:GetModule("NativeFriendMenu")
				if nativeMenu then nativeMenu:UpdateBrokerRow(row, friend) end

				return row
			end

			local sortedGroupIds = sample and sample.groupOrder or {}
			if orderedGroups then
				for _, group in ipairs(orderedGroups) do sortedGroupIds[#sortedGroupIds + 1] = group.id end
			end
			if not tContains(sortedGroupIds, "nogroup") then
				if sample then sortedGroupIds = { unpack(sortedGroupIds) } end
				sortedGroupIds[#sortedGroupIds + 1] = "nogroup"
			end

			local hideOffline = data.hideOffline
			-- Display grouped friends (BNet and WoW) in configured order
			for _, groupId in ipairs(sortedGroupIds) do
				local groupFriends = groupedFriends[groupId]
				local counts = groupCounts[groupId]

				local groupInfo = groupsData[groupId]
				if ShowBrokerGroup(groupInfo, groupFriends, hideOffline) then
					local displayed = data.filteredCount and #groupFriends or counts.online
					if not groupInfo and groupId == "nogroup" then
						groupInfo = { name = L("GROUP_NO_GROUP"), color = { r = 0.5, g = 0.5, b = 0.5 }, builtin = true }
					end

					if groupInfo and (not comparison or comparison.groups) then
						if displayedGroupCount > 0 then
							AddSeparator(tt)
						end
						displayedGroupCount = displayedGroupCount + 1

						local groupRow = tt:AddRow()
						local groupCell = groupRow:GetCell(1)

						local colorCode = "ffffffff"
						if groupInfo.color then
							colorCode = string.format(
								"ff%02x%02x%02x",
								groupInfo.color.r * 255,
								groupInfo.color.g * 255,
								groupInfo.color.b * 255
							)
						end

						local countText = groupInfo.onlineOnly and displayed == counts.total
							and tostring(displayed) or string.format("%d/%d", displayed, counts.total)
						local collapsed = groupInfo.collapsed
						local prefix = collapsed and "+ " or "- "
						local headerAlign = settings and settings.brokerGroupHeaderAlign or "LEFT"
						if headerAlign ~= "LEFT" and headerAlign ~= "CENTER" and headerAlign ~= "RIGHT" then
							headerAlign = "LEFT"
						end

						local headerName = groupInfo.virtualSmartGroup and GetSmartGroupHeader(groupInfo)
							or GetBrokerTagGroupHeader(groupInfo, groupHeaderStyle)
						local headerText = string.format("|c%s%s%s|r (%s)", colorCode, prefix, headerName, countText)
						groupCell:SetColSpan(numColumns)
						BFL.BrokerUtils.SizeSettingsComparisonCell(groupCell, comparison, numColumns, true)
						groupCell:SetJustifyH(headerAlign)
						groupCell:SetText(headerText)

						if not sample then
							groupRow:SetScript("OnEnter", function()
								groupRow:SetColor(0.2, 0.2, 0.2, 0.5)
							end)
							groupRow:SetScript("OnLeave", function()
								groupRow:SetColor(0, 0, 0, 0)
							end)

							groupRow:SetScript("OnMouseUp", function(frame, button)
								if viewState.previewData then
									return
								end
								local actualButton = button or (GetMouseButtonClicked and GetMouseButtonClicked())

								if actualButton == "LeftButton" then
									if groupInfo.virtualTagGroup or groupInfo.virtualSmartGroup then
										roster:ToggleGroup(groupId)
									elseif Groups and Groups.Toggle then
										Groups:Toggle(groupId)
									else
										return
									end
									Broker:RefreshTooltip()
								elseif actualButton == "RightButton" then
									if groupInfo.virtualSmartGroup then
										Groups:OpenSmartGroupFilter(groupInfo.smartFilterId)
									elseif BFL.OpenSimpleContextMenu then
										local items = {
											{
												type = "title",
												text = groupInfo.name,
											},
										}
										if groupInfo.virtualTagGroup then
											items[#items + 1] = { text = L("FRIEND_TAGS_EDITOR_EDIT"), func = function() friendTags:OpenSettings(groupInfo.tagId) end }
											items[#items + 1] = { text = L("MENU_CREATE_GROUP"), func = function() BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP") end }
											local count = roster:GetInvitableCount(groupId)
											if count > 0 then
												items[#items + 1] = { text = L("MENU_INVITE_GROUP") .. " (" .. count .. ")",
													func = function() roster:InviteGroupToParty(groupId) end }
											end
										elseif not groupInfo.builtin then
											table.insert(items, {
												text = L("MENU_RENAME_GROUP"),
												func = function()
													BFL.ShowInputDialog("BETTER_FRIENDLIST_RENAME_GROUP", nil, nil, groupId)
												end,
											})
											table.insert(items, {
												text = L("MENU_CHANGE_COLOR"),
												func = function()
													local FriendsList = BFL:GetModule("FriendsList")
													if FriendsList and FriendsList.OpenColorPicker then
														FriendsList:OpenColorPicker(groupId)
													end
												end,
											})
											table.insert(items, {
												text = L("MENU_DELETE_GROUP"),
												func = function()
													BFL.ShowInteractionPopup("BETTER_FRIENDLIST_DELETE_GROUP", nil, nil, groupId)
												end,
											})
										end
										BFL.OpenSimpleContextMenu(frame, "BFL_BrokerGroupDropdown", items)
									end
								end
							end)

						end
					end
					-- Render friends ONLY if not collapsed
					if groupInfo and not groupInfo.collapsed then
						for _, friend in ipairs(groupFriends) do
							RenderFriendRow(friend, comparison and not comparison.groups and "" or "    ", groupId)
							displayedCount = displayedCount + 1
							if comparison and displayedCount >= comparison.rowBudget then break end
						end
					end
					if comparison and displayedCount >= comparison.rowBudget then break end
				end
			end

			-- Footer (Empty check only)
			if displayedCount == 0 and displayedGroupCount == 0 then
				AddSeparator(tt)
				local emptyRow = tt:AddRow()
				local emptyCell = emptyRow:GetCell(1)
				emptyCell:SetColSpan(numColumns)
				BFL.BrokerUtils.SizeSettingsComparisonCell(emptyCell, comparison, numColumns, true)
				emptyCell:SetJustifyH("CENTER")
				emptyCell:SetText(C("gray", L(data.filteredEmpty and "AUTO_RAID_ASSIST_NO_RESULTS" or "BROKER_NO_FRIENDS_ONLINE")))
			end

			BFL.BrokerUtils.ApplyBrokerFontToTooltip(tt, nil, settings)
			for _, cell in ipairs(rulesetDimmedCells) do cell:SetTextColor(0.5, 0.5, 0.5) end

			local maxContentHeight = MAX_TOOLTIP_HEIGHT - footerHeight
			tt:SetMaxHeight(maxContentHeight)
			tt:UpdateLayout()
			if tt:GetWidth() < footerWidth then
				tt:SetWidth(footerWidth)
			end

			-- Add space for footer to the calculated height
			tt:SetHeight(tt:GetHeight() + footerHeight)

			-- Fix Slider Anchor (must stop at footer) - PascalCase in v2
			if tt.Slider and tt.Slider:IsShown() then
				tt.Slider:ClearAllPoints()
				tt.Slider:SetPoint("TOPRIGHT", tt, "TOPRIGHT", -10, -10)
				tt.Slider:SetPoint("BOTTOMRIGHT", tt.footerFrame, "TOPRIGHT", -10, 0)

				if tt.ScrollFrame then
					tt.ScrollFrame:SetPoint("RIGHT", tt, "RIGHT", -30, 0)
				end
			end

			tt:Show()
		end, geterrorhandler())

		if not status then
			BFL.BrokerUtils.ShowTooltipBuildError(tt, L("ERROR_TOOLTIP_DISPLAY"), err)
			if not sample then SetupTooltipAutoHide(tt, anchorFrame) end
		end

		if not sample then ActivateLiveTooltip(tt, status and observeInviteGroups) end

		return tt
	end

	function RenderBasicQTipTooltip(parent, sample)
		local tt
		if sample then
			local key = sample.tooltipKey or "BetterFriendlistSettingsBrokerSample"
			tt = BFL.BrokerUtils.AcquireSettingsTooltip(parent, key, sample, 2, { "LEFT", "RIGHT" })
		else
			BFL.BrokerUtils.DismissActiveBrokerTooltip()
			tt = LQT:AcquireTooltip(tooltipKey .. "Basic", 2, "LEFT", "RIGHT")
		end
		if not tt then return nil end
		tt:Clear()
		if not sample then
			BFL.BrokerUtils.BindBrokerTooltipCleanup(tt, TooltipCleanup)
			AnchorLiveTooltip(tt, parent)
		end
		ApplyElvUISkin(tt)
		if tt.footerFrame then tt.footerFrame:Hide() end
		tt.ScrollFrame:ClearAllPoints()
		tt.ScrollFrame:SetPoint("TOPLEFT", 8, -6)
		tt.ScrollFrame:SetPoint("BOTTOMRIGHT", -8, 6)
		local comparison = sample and sample.comparison
		CreateBasicTooltip({
			AddLine = function(_, text, r, g, b)
				local cell = (comparison and tt:AddRow() or tt:AddRow(text)):GetCell(1)
				cell:SetColSpan(2)
				if comparison then
					BFL.BrokerUtils.SizeSettingsComparisonCell(cell, comparison, 2, true)
					cell:SetText(text)
				end
				if r then cell:SetTextColor(r, g, b) end
			end,
			AddDoubleLine = function(_, label, value, lr, lg, lb, rr, rg, rb)
				local row = comparison and BFL.BrokerUtils.AddSettingsComparisonRow(tt, comparison, { label, value })
					or tt:AddRow(label, value)
				row:GetCell(1):SetTextColor(lr, lg, lb)
				row:GetCell(2):SetTextColor(rr, rg, rb)
			end,
		}, sample)
		tt:SetMaxHeight(MAX_TOOLTIP_HEIGHT)
		tt:UpdateLayout()
		tt:Show()
		if not sample then ActivateLiveTooltip(tt) end
		return tt
	end

	function Broker:RenderTooltipSample(parent, sample)
		local settings = sample.settings or BetterFriendlistDB
		local basic = settings and settings.brokerTooltipMode == "basic"
		if sample.tooltip and sample.tooltip.BFL_SettingsBasic ~= basic then
			BFL.BrokerUtils.ReleaseSettingsTooltip(sample.tooltip)
			sample.tooltip = nil
		end
		sample.settings = settings
		local tt = basic and RenderBasicQTipTooltip(parent, sample) or CreateLibQTipTooltip(parent, sample)
		if tt then tt.BFL_SettingsBasic = basic end
		local wowOnline, wowTotal, bnetOnline, bnetTotal = GetPreviewFriendCounts(settings.quickFilter, sample.friends)
		local label, icon = FormatBrokerDisplay(wowOnline, wowTotal, bnetOnline, bnetTotal, settings)
		return tt, label, icon
	end

	-- Create detail tooltip on friend line hover
	function CreateDetailTooltip(cell, data)
		if not data then
			return
		end

		ReleaseDetailTooltip()

		if not viewState.tooltip or not viewState.tooltip:IsShown() then
			return
		end

		local tt2 = BFL.BrokerUtils.GetOrCreateBrokerDetailTooltip("BetterFriendlistBrokerDetailTooltip")
		tt2:ClearLines()
		BFL.BrokerUtils.AnchorBrokerDetailTooltip(tt2, cell, viewState.tooltip)

		-- Use the same formatted name as the broker row while streaming.
		local private = BFL.StreamerMode and BFL.StreamerMode:IsActive()
		local displayName
		if private then
			displayName = GetFriendDisplayName(data)
		else
			local privacy = BFL.StreamerMode
			displayName = data.characterName and data.characterName ~= "" and data.characterName
				or (privacy and privacy.GetDisplayAccountName and privacy:GetDisplayAccountName(data.accountName, data.battleTag, data.friendLevel))
				or BFL:GetSafeAccountName(data.accountName, data.battleTag)
				or "Unknown"
		end

		tt2:SetText(displayName, GetAccentColor(1, 0.82, 0, 1))

		-- Status info
		local afk, dnd = GetBrokerStatus(data)
		if afk or dnd then
			local statusIcon = GetStatusIcon(afk, dnd)
			local statusText = afk and L("STATUS_AWAY") or L("STATUS_DND_FULL")
			tt2:AddDoubleLine(C("ltblue", L("STATUS_LABEL")), statusIcon .. " " .. C("gold", statusText))
		end

		-- Game/Client info with icon
		local game, gameName = GetFriendGameDisplay(data, 14)
		if game ~= "" then
			tt2:AddDoubleLine(C("ltblue", L("GAME_LABEL")), game)
			if data.type == "bnet" and data.client ~= (BNET_CLIENT_WOW or "WoW")
				and not BFL.ShouldHideGameActivity(data.friendLevel) then
				local activity = BFL.GetGameActivity(data.gameAccountInfo)
				if activity and activity ~= gameName then tt2:AddLine(activity, 1, 1, 1, true) end
			end
		end

		-- WoW-specific details
		if data.client == "WoW" then
			-- Realm
			local location, locationKind = GetDisplayLocation(data)
			if location ~= "" then
				tt2:AddDoubleLine(C("ltblue", L(locationKind == "ruleset" and "RULESET_LABEL" or "REALM_LABEL")), location)
			end

			-- Class (with color)
			if data.className and data.className ~= "UNKNOWN" then
				tt2:AddDoubleLine(C("ltblue", L("CLASS_LABEL")), C(data.className, _G[data.className] or data.className))
			end

			-- Faction with icon
			if data.factionName and data.factionName ~= "" then
				local factionIcon = GetFactionIcon(data.factionName)
				tt2:AddDoubleLine(C("ltblue", L("FACTION_LABEL")), factionIcon .. " " .. data.factionName)
			end
		end

		-- Zone/Area
		if data.area and data.area ~= "" then
			tt2:AddDoubleLine(C("ltblue", L("ZONE_LABEL")), data.area)
		end

		-- Notes
		if not private and data.note and data.note ~= "" then
			tt2:AddLine(" ")
			tt2:AddLine(C("ltblue", L("NOTE_LABEL")))
			tt2:AddLine(data.note, 1, 1, 1, true)
		end

		local FriendTags = BFL:GetModule("FriendTags")
		local tagText = FriendTags and FriendTags.GetBrokerTextForFriend and FriendTags:CanDisplayTags("tooltip")
			and FriendTags:GetBrokerTextForFriend(data)
		if tagText and tagText ~= "" then
			tt2:AddLine(" ")
			tt2:AddLine(C("ltblue", (BFL.L and BFL.L.FRIEND_TAGS_TOOLTIP_TITLE) or "Friend Tags"))
			tt2:AddLine(tagText, 0.50, 0.78, 1.00, true)
		end

		-- Broadcast message (BNet only)
		if not private and data.type == "bnet" and data.broadcast and data.broadcast ~= "" then
			tt2:AddLine(" ")
			tt2:AddLine(C("ltblue", L("BROADCAST_LABEL")))
			tt2:AddLine(data.broadcast, 1, 1, 1, true)

			-- Broadcast time
			if data.broadcastTime then
				local timeSince = time() - data.broadcastTime
				local timeText = SecondsToTime(timeSince)
				tt2:AddLine(C("ltgray", string.format(L("ACTIVE_SINCE_FMT"), timeText)))
			end
		end

		local known = BFL:GetModule("KnownCharacters")
		if known then known:AddTooltipLines(tt2, data) end
		tt2:Show()
		viewState.detailTooltip = tt2
	end

	return CreateLibQTipTooltip, CreateAdvancedTooltip
end
