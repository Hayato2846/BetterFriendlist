local _, namespace = ...
local BFL = namespace.BFL
local ADDON_NAME = "BetterFriendlist"
local L = BFL.L
local GetBFLInviteRestrictionText, GetFriendsList, GetGroups, BFL_IsOwnMenuContext, BFL_SafeContextValue =
	BFL.NativeMenuSources()
BFL.NativeMenuSources = nil

local function BFL_SafeFieldValue(tableValue, key)
	if BFL:IsSecret(tableValue) or not tableValue then
		return nil
	end
	local ok, value = pcall(function()
		return tableValue[key]
	end)
	if not ok or BFL:IsSecret(value) then
		return nil
	end
	return value
end
local function BFL_NumberOrNil(value)
	if type(value) == "number" then
		return value
	end
	if type(value) == "string" then
		return tonumber(value)
	end
	return nil
end
local function BFL_FirstSafeText(...)
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		if not BFL:IsSecret(value) then
			if value and value ~= "" then
				return value
			end
		end
	end
	return UNKNOWN or "Unknown"
end

-- Fix for "Copy Character Name" protected action error
-- Replaces the protected Blizzard button with a safe BFL version in generic menus
-- Helper: Build the copy-name click handler (shared between replace and fallback)
local function BFL_BuildCopyNameHandler(contextData, menuTypeWrapper)
	return function()
		-- Resolve Name Lazy (at click time) for maximum accuracy
		local copyNameText = nil

		if contextData.bnetIDAccount then
			local accountInfo = C_BattleNet.GetAccountInfoByID(contextData.bnetIDAccount)
			if accountInfo then
				-- 1. Try Character Name (if in-game)
				if accountInfo.gameAccountInfo and accountInfo.gameAccountInfo.characterName then
					local charName = accountInfo.gameAccountInfo.characterName
					local realmName = accountInfo.gameAccountInfo.realmName
					copyNameText = BFL.GetCopyCharacterName(charName, realmName)
				end

				-- 2. Try BattleTag (if Valid and Character Name failed, or as backup)
				if (not copyNameText or copyNameText == "") and accountInfo.battleTag then
					copyNameText = accountInfo.battleTag
				end

				-- 3. Try Real Name (Account Name) if nothing else
				-- [STREAMER MODE CHECK] Never expose Real ID in Streamer Mode
				if (not copyNameText or copyNameText == "") and accountInfo.accountName then
					if BFL.StreamerMode and BFL.StreamerMode:IsActive() then
						copyNameText = accountInfo.battleTag or "Unknown"
					else
						copyNameText =
							BFL:GetSafeAccountName(accountInfo.accountName, accountInfo.battleTag)
					end
				end
			end
		end

		-- 4. Fallback to contextData.name (Generic)
		if not copyNameText or copyNameText == "" then
			copyNameText = BFL.GetUnitPopupCharacterName(contextData)

			-- Special handling for Who List
			if menuTypeWrapper == "WHO" and (contextData.index or contextData.whoIndex) then
				local index = contextData.whoIndex or contextData.index
				local info = C_FriendList.GetWhoInfo(index)
				if info and info.fullName then
					copyNameText = BFL.GetCopyCharacterName(info.fullName)
				end
			end
		end

		local editBoxWidth = 280
		StaticPopupDialogs["BETTERFRIENDLIST_COPY_URL"] = {
			text = L.COPY_CHARACTER_NAME_POPUP_TITLE,
			button1 = CLOSE,
			hasEditBox = true,
			editBoxWidth = editBoxWidth,
			OnShow = function(self)
				self.EditBox:SetText(copyNameText or "")
				self.EditBox:SetFocus()
				self.EditBox:HighlightText()
				self.EditBox:SetScript("OnKeyUp", function(editBox, key)
					if IsControlKeyDown() and key == "C" then
						editBox:GetParent():Hide()
					end
				end)
				if BFL.BrokerUtils and BFL.BrokerUtils.FixCopyStaticPopupLayout then
					BFL.BrokerUtils.FixCopyStaticPopupLayout(self, editBoxWidth)
				end
			end,
			EditBoxOnEnterPressed = function(self)
				self:GetParent():Hide()
			end,
			EditBoxOnEscapePressed = function(self)
				self:GetParent():Hide()
			end,
			timeout = 0,
			whileDead = true,
			hideOnEscape = true,
			preferredIndex = 3,
		}
		local dialog = StaticPopup_Show("BETTERFRIENDLIST_COPY_URL")
		if dialog and BFL.BrokerUtils and BFL.BrokerUtils.FixCopyStaticPopupLayout then
			BFL.BrokerUtils.FixCopyStaticPopupLayout(dialog, editBoxWidth)
		end
	end
end

local function BFL_ReplaceCopyNameButton(owner, rootDescription, contextData, menuTypeWrapper, nativeRow)
	if not nativeRow and not BFL_IsOwnMenuContext(contextData) then
		return
	end
	if not rootDescription or not rootDescription.EnumerateElementDescriptions then
		return
	end

	-- Check if this BNet friend has multiple WoW game accounts (submenu mode)
	-- Only WoW accounts have a character name to copy
	local multiAccountEntries
	if contextData and contextData.bnetIDAccount then
		local FriendsListModule = GetFriendsList()
		if FriendsListModule and FriendsListModule:GetFriendsForBackground() then
			for _, f in ipairs(FriendsListModule:GetFriendsForBackground()) do
				if f.type == "bnet" and f.bnetAccountID == contextData.bnetIDAccount then
					if f.gameAccounts and #f.gameAccounts > 1 then
						local wowAccounts = {}
						for _, ga in ipairs(f.gameAccounts) do
							if ga.clientProgram == (BNET_CLIENT_WOW or "WoW") then
								local entry = FriendsListModule:BuildAccountDisplay(ga, f)
								if entry then
									wowAccounts[#wowAccounts + 1] = entry
								end
							end
						end
						if #wowAccounts > 1 then
							multiAccountEntries = wowAccounts
							-- Sort alphabetically by character name
							table.sort(multiAccountEntries, function(a, b)
								local aName = (a.raw and a.raw.characterName) or a.text or ""
								local bName = (b.raw and b.raw.characterName) or b.text or ""
								return tostring(aName):lower() < tostring(bName):lower()
							end)
						end
					end
					break
				end
			end
		end
	end

	local targetText = COPY_CHARACTER_NAME -- Blizzard global string
	local foundAndReplaced = false

	-- Helper: Build a copy handler for a specific name string
	local function BuildCopyHandler(copyNameText)
		return function()
			local editBoxWidth = 280
			StaticPopupDialogs["BETTERFRIENDLIST_COPY_URL"] = {
				text = L.COPY_CHARACTER_NAME_POPUP_TITLE,
				button1 = CLOSE,
				hasEditBox = true,
				editBoxWidth = editBoxWidth,
				OnShow = function(self)
					self.EditBox:SetText(copyNameText or "")
					self.EditBox:SetFocus()
					self.EditBox:HighlightText()
					self.EditBox:SetScript("OnKeyUp", function(editBox, key)
						if IsControlKeyDown() and key == "C" then
							editBox:GetParent():Hide()
						end
					end)
					if BFL.BrokerUtils and BFL.BrokerUtils.FixCopyStaticPopupLayout then
						BFL.BrokerUtils.FixCopyStaticPopupLayout(self, editBoxWidth)
					end
				end,
				EditBoxOnEnterPressed = function(self)
					self:GetParent():Hide()
				end,
				EditBoxOnEscapePressed = function(self)
					self:GetParent():Hide()
				end,
				timeout = 0,
				whileDead = true,
				hideOnEscape = true,
				preferredIndex = 3,
			}
			local dialog = StaticPopup_Show("BETTERFRIENDLIST_COPY_URL")
			if dialog and BFL.BrokerUtils and BFL.BrokerUtils.FixCopyStaticPopupLayout then
				BFL.BrokerUtils.FixCopyStaticPopupLayout(dialog, editBoxWidth)
			end
		end
	end

	-- Wrap in pcall: if Blizzard's button is restricted/protected, SetResponder
	-- can throw a taint error which would kill the entire function and prevent
	-- the fallback from running.
	pcall(function()
		for _, elementDescription in rootDescription:EnumerateElementDescriptions() do
			-- Check text (handle function or string)
			local text
			if nativeRow then
				text = BFL.Compat.GetMenuElementText(elementDescription)
			else
				text = elementDescription.text
			end
			if BFL:IsSecret(text) then text = nil end
			if not nativeRow and type(text) == "function" then
				local success, result = pcall(text)
				if success then
					text = result
				end
			end

			-- Check for match: Text match OR Data match
			local isMatch = false

			-- Match by global string (localized) or fallback english
			if
				text
				and (
					text == targetText
					or text == "Copy Character Name"
					or (L and text == L.MENU_COPY_CHARACTER_NAME)
				)
			then
				isMatch = true
			-- Match by internal data key (Blizzard usually uses this for UnitPopup)
			else
				local data = elementDescription.data
				isMatch = not BFL:IsSecret(data) and data == "COPY_CHARACTER_NAME"
			end

			if isMatch then
				-- Keep the existing action if this client rejects a proxy change.
				if nativeRow then foundAndReplaced = true end
				if multiAccountEntries and #multiAccountEntries > 1 then
					-- Multi-account: Convert to submenu
					elementDescription:SetResponder(function()
						return MenuResponse and MenuResponse.Open or false
					end)

					-- Update text to our localized version
					if L and L.MENU_COPY_CHARACTER_NAME then
						if elementDescription.SetText then
							elementDescription:SetText(L.MENU_COPY_CHARACTER_NAME)
						else
							elementDescription.text = L.MENU_COPY_CHARACTER_NAME
						end
					end

					-- Add character entries as submenu children
					for _, entry in ipairs(multiAccountEntries) do
						local displayText = entry.text or "Unknown"
						local charName = entry.raw and entry.raw.characterName or "Unknown"
						local realmName = entry.raw and entry.raw.realmName or ""
						local copyText = BFL.GetCopyCharacterName(charName, realmName)
						elementDescription:CreateButton(displayText, BuildCopyHandler(copyText))
					end
				else
					-- Single account or non-BNet: Hijack the click handler directly
					elementDescription:SetResponder(BFL_BuildCopyNameHandler(contextData, menuTypeWrapper))

					-- Update text to our localized version if available
					if L and L.MENU_COPY_CHARACTER_NAME then
						if elementDescription.SetText then
							elementDescription:SetText(L.MENU_COPY_CHARACTER_NAME)
						else
							elementDescription.text = L.MENU_COPY_CHARACTER_NAME
						end
					end
				end

				foundAndReplaced = true
				break
			end
		end
	end)

	-- If not found or replacement failed (protected button), add our own safe button
	if not foundAndReplaced and rootDescription.CreateButton then
		local buttonText = (L and L.MENU_COPY_CHARACTER_NAME) or "Copy Character Name"
		if multiAccountEntries and #multiAccountEntries > 1 then
			-- Add as submenu with all character entries
			local submenu = rootDescription:CreateButton(buttonText, function()
				return MenuResponse and MenuResponse.Open or false
			end)
			if submenu and submenu.CreateButton then
				for _, entry in ipairs(multiAccountEntries) do
					local displayText = entry.text or "Unknown"
					local charName = entry.raw and entry.raw.characterName or "Unknown"
					local realmName = entry.raw and entry.raw.realmName or ""
					local copyText = BFL.GetCopyCharacterName(charName, realmName)
					submenu:CreateButton(displayText, BuildCopyHandler(copyText))
				end
			end
		else
			rootDescription:CreateButton(buttonText, BFL_BuildCopyNameHandler(contextData, menuTypeWrapper))
		end
	end
end

local function BFL_GetDisplayedInviteTypeSafe(guid)
	if BFL:IsSecret(guid) or type(guid) ~= "string" or guid == "" or not GetDisplayedInviteType then
		return nil
	end

	local ok, inviteType = pcall(GetDisplayedInviteType, guid)
	if ok and not BFL:IsSecret(inviteType) and type(inviteType) == "string" then
		return inviteType
	end
	return nil
end

local function BFL_GetInviteButtonText(inviteType)
	local fallback = PARTY_INVITE or INVITE or "Invite"
	if inviteType == "SUGGEST_INVITE" or inviteType == "SUGGEST_INVITE_CROSS_FACTION" then
		return SUGGEST_INVITE or fallback
	elseif inviteType == "REQUEST_INVITE" or inviteType == "REQUEST_INVITE_CROSS_FACTION" then
		return REQUEST_INVITE or fallback
	elseif inviteType == "INVITE_CROSS_FACTION" and TRAVEL_PASS_INVITE_CROSS_FACTION then
		return TRAVEL_PASS_INVITE_CROSS_FACTION
	end
	return fallback
end

local function BFL_InvokeBNetInviteOrRequest(entry)
	if not entry or entry.isInvitable == false or not entry.gameAccountID then
		return false
	end
	if BFL.IsForever then
		local allowed, reason = BFL.ValidateForeverInviteTarget(entry.raw or entry)
		if not allowed then return false, reason end
	end

	local inviteType = entry.inviteType or BFL_GetDisplayedInviteTypeSafe(entry.playerGuid)
	if FriendsFrame_InviteOrRequestToJoin and entry.playerGuid then
		FriendsFrame_InviteOrRequestToJoin(entry.playerGuid, entry.gameAccountID)
		return true
	elseif (inviteType == "REQUEST_INVITE" or inviteType == "REQUEST_INVITE_CROSS_FACTION") and BNRequestInviteFriend then
		BNRequestInviteFriend(entry.gameAccountID)
		return true
	elseif BFL.BNInviteFriend then
		BFL.BNInviteFriend(entry.gameAccountID)
		return true
	end
	return false
end

local function BFL_InvokeVerifiedMenuInvite(friends, entry, directInviteIdentity)
	if InCombatLockdown() then return false end
	local account, reason = friends:GetLiveMenuInviteAccount(entry)
	if not account then return false, reason end

	-- Use addon-owned arguments and the party APIs. The FriendsFrame
	-- wrapper also changes shared HelpTip state.
	local guid = entry.playerGuid
	if guid == nil or guid == "" then
		if directInviteIdentity and friends:IsOnlyOnlineMenuInviteAccount(directInviteIdentity, entry.gameAccountID) then
			return BFL.BNInviteFriend(entry.gameAccountID)
		end
		return false, ERR_TRAVEL_PASS_NO_INFO
	end
	if BFL.IsGUIDInGroup then
		local grouped = BFL.IsGUIDInGroup(guid, LE_PARTY_CATEGORY_HOME)
		if BFL:IsSecret(grouped) or grouped then return false end
	end
	local action = BFL_GetDisplayedInviteTypeSafe(guid)
	if action ~= entry.inviteType then return false, ERR_TRAVEL_PASS_NO_INFO end
	if action == "REQUEST_INVITE" or action == "REQUEST_INVITE_CROSS_FACTION" then
		if not BNRequestInviteFriend then return false end
		BNRequestInviteFriend(entry.gameAccountID)
		return true
	end
	if action == "SUGGEST_INVITE" or action == "SUGGEST_INVITE_CROSS_FACTION" then
		local full = C_PartyInfo and C_PartyInfo.IsPartyFull and C_PartyInfo.IsPartyFull()
		if BFL:IsSecret(full) or full then return false, ERR_GROUP_FULL end
	elseif action ~= "INVITE" and action ~= "INVITE_CROSS_FACTION" then
		return false
	end
	return BFL.BNInviteFriend(entry.gameAccountID)
end

if BFL.IsForever then
	local function GetGamepadInviteTarget(friends, friend)
		local field = friends.GetReadableInviteField
		local kind = field(friends, friend, "type")
		if field(friends, friend, "connected") ~= true then return end
		if kind == "wow" then
			local name = field(friends, friend, "name")
			if type(name) == "string" and name ~= "" and not BFL.GetForeverRulesetInviteRestriction(friend) then return name end
		elseif kind == "bnet" then
			return nil, friends:GetInviteAccountEntries(friend)
		end
	end

	local function GetGamepadInviteType(entry)
		if not entry.isInvitable then return end
		local inviteType = BFL_GetDisplayedInviteTypeSafe(entry.playerGuid)
		if inviteType == "INVITE" or inviteType == "INVITE_CROSS_FACTION" then return inviteType end
	end

	function BFL:CanInviteGamepadFriend(friend, identity)
		if identity == nil then identity = BFL.FriendActions.Capture(friend) end
		if not BFL.FriendActions.Resolve(identity, false) then return false end
		local name, accounts = GetGamepadInviteTarget(GetFriendsList(), friend)
		if name then return true end
		for _, entry in ipairs(accounts or {}) do
			if GetGamepadInviteType(entry) then return true end
		end
		return false
	end

	function BFL:InviteGamepadFriend(friend, chooseCharacter, identity)
		if identity == nil then identity = BFL.FriendActions.Capture(friend) end
		if not BFL.FriendActions.Resolve(identity) then return end
		local friends = GetFriendsList()
		local name, accounts = GetGamepadInviteTarget(friends, friend)
		if name and identity.kind == "wow" then
			BFL.InviteUnit(identity.name)
			return
		end
		if not accounts then return end

		local friendUID = friends:GetReadableInviteField(friend, "uid")
		local choices = {}
		local reason
		for _, entry in ipairs(accounts) do
			local inviteType = GetGamepadInviteType(entry)
			if inviteType then
				entry.inviteType = inviteType
				choices[#choices + 1] = {
					text = entry.text,
					notCheckable = true,
					func = function()
						if not BFL.FriendActions.ResolveGameAccount(identity, entry.gameAccountID, entry.playerGuid) then return end
						local invited, failure = BFL_InvokeVerifiedMenuInvite(friends, entry)
						if invited and friendUID then
							friends:SetLastInvitedAccountID(friendUID, entry.gameAccountID)
						elseif failure then
							UIErrorsFrame:AddExternalErrorMessage(failure)
						end
					end,
				}
			else
				reason = reason or entry.restrictionText
			end
		end
		if #choices == 1 then
			choices[1].func()
		elseif #choices > 1 then
			table.insert(choices, 1, { text = L.INVITE_ACCOUNT_PICKER_TITLE, isTitle = true, notCheckable = true })
			chooseCharacter(choices)
		else
			UIErrorsFrame:AddExternalErrorMessage(reason or ERR_TRAVEL_PASS_NO_INFO)
		end
	end
end

-- Multi-Game-Account: Replace Blizzard's single invite button with a character picker submenu
-- Only for BNet friend menus where the friend has multiple invitable WoW accounts
local function BFL_ReplaceInviteButton(owner, rootDescription, contextData)
	if not BFL_IsOwnMenuContext(contextData) then
		return
	end
	if not rootDescription or not rootDescription.EnumerateElementDescriptions then
		return
	end
	if not contextData or not contextData.bnetIDAccount then
		return
	end

	-- Find friend data from FriendsList module
	local FriendsList = GetFriendsList()
	if not FriendsList or not FriendsList:GetFriendsForBackground() then
		return
	end

	local friendData
	for _, f in ipairs(FriendsList:GetFriendsForBackground()) do
		if f.type == "bnet" and f.bnetAccountID == contextData.bnetIDAccount then
			friendData = f
			break
		end
	end

	-- Only enhance for friends with multiple invitable accounts
	if not friendData then
		return
	end
	if not friendData.invitableAccounts then
		return
	end
	if #friendData.invitableAccounts <= 1 then
		return
	end

	-- Text/data keys used by Blizzard's invite buttons
	local inviteTexts = {}
	if PARTY_INVITE then
		inviteTexts[PARTY_INVITE] = true
	end
	if SUGGEST_INVITE then
		inviteTexts[SUGGEST_INVITE] = true
	end
	if REQUEST_INVITE then
		inviteTexts[REQUEST_INVITE] = true
	end

	local inviteDataKeys = {
		["BN_INVITE"] = true,
		["BN_SUGGEST_INVITE"] = true,
		["BN_REQUEST_INVITE"] = true,
	}

	local friendUID = FriendsList:GetFriendUID(friendData)
	local lastInvited = friendUID and FriendsList:GetLastInvitedAccountID(friendUID) or nil

	local entries = {}
	for _, ga in ipairs(friendData.invitableAccounts) do
		local entry = FriendsList:BuildAccountDisplay(ga, friendData)
		if entry then
			entry.isPreferred = lastInvited and entry.gameAccountID == lastInvited or false
			entry.inviteType = BFL_GetDisplayedInviteTypeSafe(entry.playerGuid)
			entry.inviteText = BFL_GetInviteButtonText(entry.inviteType)
			entries[#entries + 1] = entry
		end
	end

	local inviteText = entries[1] and entries[1].inviteText
	local mixedInviteTypes = false
	for _, entry in ipairs(entries) do
		if entry.inviteText ~= inviteText then
			mixedInviteTypes = true
			break
		end
	end

	local function GetRestrictionText(restriction)
		return GetBFLInviteRestrictionText(restriction, L)
	end

	local function FormatEntryText(entry)
		local label = entry.text or "Unknown"
		if mixedInviteTypes and entry.inviteText then
			label = entry.inviteText .. ": " .. label
		end
		if entry.isPreferred then
			label = "* " .. label
		end

		if not entry.isInvitable then
			local reason = GetRestrictionText(entry.restriction)
			if reason and reason ~= "" then
				label = label .. " (" .. reason .. ")"
			else
				label = label .. " (Not invitable)"
			end
		end
		return label
	end

	table.sort(entries, function(a, b)
		if a.isPreferred ~= b.isPreferred then
			return a.isPreferred
		end

		local aName = (a.raw and a.raw.characterName) or a.text or ""
		local bName = (b.raw and b.raw.characterName) or b.text or ""
		return tostring(aName):lower() < tostring(bName):lower()
	end)

	pcall(function()
		local elementCount = 0
		for _, elementDescription in rootDescription:EnumerateElementDescriptions() do
			elementCount = elementCount + 1
			local text = elementDescription.text
			if type(text) == "function" then
				local fOk, fResult = pcall(text)
				if fOk then
					text = fResult
				end
			end
			local dataVal = elementDescription.data

			local isInvite = false
			if text and inviteTexts[text] then
				isInvite = true
			elseif dataVal and inviteDataKeys[tostring(dataVal)] then
				isInvite = true
			end

			if isInvite then
				local replacementText = mixedInviteTypes
						and (TRAVEL_PASS_INVITE or PARTY_INVITE or INVITE or "Invite")
					or inviteText
				if replacementText then
					if elementDescription.SetText then
						elementDescription:SetText(replacementText)
					else
						elementDescription.text = replacementText
					end
				end
				-- Convert from single-click button to submenu parent
				-- Suppress original handler: return MenuResponse.Open to keep submenu visible
				elementDescription:SetResponder(function()
					return MenuResponse and MenuResponse.Open or false
				end)

				-- Add character entries as submenu children
				for _, entry in ipairs(entries) do
					local displayText = FormatEntryText(entry)
					elementDescription:CreateButton(displayText, function()
						if not BFL.FriendActions.ResolveInvitableGameAccount(contextData.bflFriendAction,
							entry.gameAccountID, entry.playerGuid) then return end
						local didInvite = BFL_InvokeBNetInviteOrRequest(entry)
						if didInvite and friendUID and entry.gameAccountID then
							FriendsList:SetLastInvitedAccountID(friendUID, entry.gameAccountID)
						end
					end)
				end
				break -- Only one invite button should be visible at a time
			end
		end
	end)
end

local function BFL_AddGroupMembershipButtons(groupsButton, friendUID, usePrivateDialog, expectedGroupKey)
	local DB = BFL:GetModule("DB")
	local friendCurrentGroups = {}
	if DB then
		for _, gid in ipairs(DB:GetFriendGroups(friendUID, expectedGroupKey)) do
			friendCurrentGroups[gid] = true
		end
	end

	-- Add "Create Group" option at the top
	groupsButton:CreateButton(L.MENU_CREATE_GROUP, function()
		local data = friendUID
		if expectedGroupKey ~= nil then
			data = { uid = friendUID, groupKey = expectedGroupKey }
		end
		BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP_AND_ADD_FRIEND", nil, nil, data, usePrivateDialog)
	end)

	-- Add "Remove from All Groups" button immediately after Create Group (User request)
	if next(friendCurrentGroups) then
		-- Add "Remove from All Groups" button
		groupsButton:CreateButton(L.MENU_REMOVE_ALL_GROUPS, function()
			if DB and DB:SetFriendGroups(friendUID, nil, true, expectedGroupKey) then
				-- Force full display refresh - group membership affects display structure
				BFL:ForceRefreshFriendsList()
			end
		end)
	end

	-- Add "Remove from Recently Added" button if friend is in the Recently Added group
	local RecentlyAddedModule = BFL:GetModule("RecentlyAdded")
	if RecentlyAddedModule and RecentlyAddedModule:IsFriendRecentlyAdded(friendUID) then
		groupsButton:CreateButton(L.MENU_REMOVE_RECENTLY_ADDED or "Remove from Recently Added", function()
			RecentlyAddedModule:RemoveFriend(friendUID)
			BFL:ForceRefreshFriendsList()
		end)
	end

	-- Match the multi-selection menu, including groups with equal saved order.
	local groups = GetGroups()
	if not groups then return end
	local divider = false
	for _, group in ipairs(groups:GetDisplayOrder(groups:GetAll())) do
		if not group.builtin and not group.ruleset and not group.virtualTagGroup then
			if not divider then
				groupsButton:CreateDivider()
				divider = true
			end
			local groupId = group.id
			local checkbox = groupsButton:CreateCheckbox(group.name, function()
				return DB and DB:IsFriendInGroup(friendUID, groupId, expectedGroupKey) or false
			end, function()
				if groups:ToggleFriendInGroup(friendUID, groupId, expectedGroupKey) then
					BFL:ForceRefreshFriendsList()
				end
			end)
			if checkbox and BFL.StyleSimpleMenuCheckbox then BFL.StyleSimpleMenuCheckbox(checkbox) end
		end
	end
end

local function AppendContactNoteActions(ContactMemory, rootDescription, contextData, friendData, friendUID, getDisplayName, contextName, battleTag)
	if ContactMemory and ContactMemory.IsEnabled and ContactMemory:IsEnabled() then
		local contactKey = friendData and ContactMemory:ResolveContactKeyFromFriend(friendData)
			or ContactMemory:ResolveContactKeyFromContext(contextData)
			or ContactMemory:ResolveContactKeyFromFriend(friendUID)
		if contactKey then
			ContactMemory:UpsertContact("friend-menu", {
				key = contactKey,
				displayName = BFL_FirstSafeText(contextName, battleTag),
				battleTag = battleTag,
				normalizedName = friendData and friendData.name or contextName,
			})
			ContactMemory:PopulateMenu(rootDescription, contactKey, getDisplayName, function()
				BFL:ForceRefreshFriendsList()
			end)
		end
	end
end

local function FindCachedBNetContact(friends, accountID)
	for _, friend in ipairs(friends) do
		if friend.type == "bnet" and friend.bnetAccountID == accountID then return friend end
	end
end

local function AddGroupsToFriendMenu(owner, rootDescription, contextData, verifiedFriend, isBNetMenu)
	if not contextData or not rootDescription or not rootDescription.CreateButton then
		return
	end

	local isOwnMenu = BFL_IsOwnMenuContext(contextData)
	local hasBFLFriend = isOwnMenu or verifiedFriend ~= nil
	local allowApiFallbacks = isOwnMenu or not BFL.HasSecretValues

	-- Native Menu.ModifyMenu callbacks may receive secret-backed contextData on 12.x.
	-- Read only shallow, pcall-protected values here; keep full fallback logic for BFL-owned menus.
	if BFL_SafeContextValue(contextData, "bflWhoPlayerMenu") or _G.BetterFriendlist_IsWhoPlayerMenu then
		return
	end

	local bnetIDAccount = BFL_NumberOrNil(BFL_SafeContextValue(contextData, "bnetIDAccount"))
	local battleTag = BFL_SafeContextValue(contextData, "battleTag")
	local contextName = BFL_SafeContextValue(contextData, "name")
	local contextIndex = BFL_NumberOrNil(BFL_SafeContextValue(contextData, "index"))
	local contextFriendsList = BFL_NumberOrNil(BFL_SafeContextValue(contextData, "friendsList"))
	local contextGUID = BFL_SafeContextValue(contextData, "guid")
	local contextUID = BFL_SafeContextValue(contextData, "uid")
	local streamerDisplayName = BFL_SafeContextValue(contextData, "bfl_streamerDisplayName")

	local accountInfo = BFL_SafeContextValue(contextData, "accountInfo")
	bnetIDAccount = bnetIDAccount or BFL_NumberOrNil(BFL_SafeFieldValue(accountInfo, "bnetAccountID"))
	battleTag = battleTag or BFL_SafeFieldValue(accountInfo, "battleTag")
	battleTag = type(battleTag) == "string" and battleTag:match("^[^#%s]+#%d+$") or nil
	isBNetMenu = isBNetMenu or bnetIDAccount ~= nil or battleTag ~= nil
	if not isBNetMenu then contextName = BFL.GetUnitPopupCharacterName(contextData) end

	local DB = BFL:GetModule("DB")
	contextUID = isOwnMenu and type(contextUID) == "string" and contextUID or nil

	if
		not verifiedFriend
		and not bnetIDAccount
		and not battleTag
		and not contextName
		and not contextIndex
		and not contextFriendsList
		and not contextGUID
		and not contextUID
	then
		return
	end

	local friendUID
	local friendData = verifiedFriend

	-- Prefer BFL's already-cached FriendsList data. This is the only resolver used by
	-- native secret-value menus.
	local FriendsList = GetFriendsList()
	if FriendsList and verifiedFriend then
		friendUID = FriendsList:GetFriendUID(verifiedFriend)
	elseif FriendsList and FriendsList:GetFriendsForBackground() then
		if contextUID and not isBNetMenu and FriendsList.ResolveFriendByUID then
			friendData = FriendsList:ResolveFriendByUID(contextUID)
			if friendData then friendUID = contextUID end
		end

		if not friendUID and isBNetMenu then
			for _, friend in ipairs(FriendsList:GetFriendsForBackground()) do
				if friend.type == "bnet" then
					local cachedID = BFL_NumberOrNil(BFL_SafeFieldValue(friend, "bnetAccountID"))
					local cachedTag = BFL_SafeFieldValue(friend, "battleTag")
					local idMatches = bnetIDAccount and bnetIDAccount == cachedID
					local tagMatches = battleTag and battleTag == cachedTag
					local idConflicts = bnetIDAccount and cachedID and not idMatches
					local tagConflicts = battleTag and type(cachedTag) == "string" and cachedTag ~= "" and not tagMatches
					if (idMatches or tagMatches) and not idConflicts and not tagConflicts then
						if friendData then return end -- An ambiguous match must not pick the first account.
						friendData = friend
						friendUID = FriendsList:GetFriendUID(friend)
					end
				end
			end
		elseif not friendUID and contextGUID then
			for _, friend in ipairs(FriendsList:GetFriendsForBackground()) do
				local friendGUID = friend.gameAccountInfo and friend.gameAccountInfo.playerGuid
				local guidMatch = contextGUID
					and friend.type == "bnet"
					and not BFL:IsSecret(friendGUID)
					and friendGUID == contextGUID
				if guidMatch then
					friendData = friend
					friendUID = FriendsList:GetFriendUID(friend)
					break
				end
			end
		end
		if not friendUID and not isBNetMenu and (contextIndex or contextFriendsList or contextName or contextGUID) then
			local resolvedIndex = not contextName and not contextGUID
				and (contextIndex or (isOwnMenu and contextFriendsList))
			local normalizedContextName = type(contextName) == "string" and contextName ~= ""
					and BFL:NormalizeWoWFriendName(contextName)
				or nil
			for _, friend in ipairs(FriendsList:GetFriendsForBackground()) do
				if friend.type == "wow" then
					local normalizedFriendName = friend.name and BFL:NormalizeWoWFriendName(friend.name)
						or nil
					local indexMatch = resolvedIndex and friend.index == resolvedIndex
					local friendGUID = BFL_SafeFieldValue(friend, "guid")
					local guidMatch = contextGUID and friendGUID == contextGUID
					local nameMatch = normalizedContextName and normalizedFriendName == normalizedContextName
						and not (contextGUID and friendGUID)
					if indexMatch or guidMatch or nameMatch then
						friendData = friend
						friendUID = FriendsList:GetFriendUID(friend)
						if guidMatch then break end
					end
				end
			end
		end
	end

	-- BFL-created menus may still use API fallbacks. Native secret-value menus must not.
	if not friendUID and allowApiFallbacks then
		if isBNetMenu then
			local getAccount = C_BattleNet and C_BattleNet.GetAccountInfoByID
			if bnetIDAccount and getAccount then
				local liveAccount = getAccount(bnetIDAccount)
				local liveTag = BFL_SafeFieldValue(liveAccount, "battleTag")
				if BFL_SafeFieldValue(liveAccount, "isFriend") == true
					and type(liveTag) == "string" and liveTag:match("^[^#%s]+#%d+$")
					and (not battleTag or liveTag == battleTag)
				then
					friendUID = "bnet_" .. liveTag
				end
			end
		elseif type(contextName) == "string" and contextName ~= "" then
			local cleanContextName = contextName
			if string.find(cleanContextName, "-") then
				local cName, cRealm = strsplit("-", cleanContextName, 2)
				if cRealm then
					cleanContextName = cName .. "-" .. cRealm:gsub("%s+", "")
				end
			end

			if BNGetNumFriends and (not BFL.IsBattleNetFriendsListEnabled or BFL.IsBattleNetFriendsListEnabled()) then
				local numBNet = BNGetNumFriends()
				for i = 1, numBNet do
					local accountInfo = BFL.GetBNetFriendInfo and BFL.GetBNetFriendInfo(i)
					if
						accountInfo
						and accountInfo.gameAccountInfo
						and accountInfo.gameAccountInfo.characterName
					then
						local charName = accountInfo.gameAccountInfo.characterName
						local realmName = accountInfo.gameAccountInfo.realmName
						local fullName = charName
						local normalizedFullName = charName

						if realmName and realmName ~= "" then
							fullName = charName .. "-" .. realmName
							normalizedFullName = charName .. "-" .. realmName:gsub("%s+", "")
						end

						if
							fullName == contextName
							or normalizedFullName == contextName
							or normalizedFullName == cleanContextName
							or fullName == cleanContextName
							or charName == contextName
						then
							if accountInfo.battleTag then
								friendUID = "bnet_" .. accountInfo.battleTag
								break
							end
						end
					end
				end
			end

			if not friendUID then
				local targetName = BFL.NormalizePlayerIdentityName
					and BFL.NormalizePlayerIdentityName(contextName)
					or contextName

				local normalized = BFL:NormalizeWoWFriendName(targetName)
				if not BFL:IsActionRestricted() and BFL.GetWoWFriendInfo(normalized or targetName) then
					friendUID = "wow_" .. (normalized or targetName)
				end
			end
		end
	end

	if not friendUID then
		return
	end

	local expectedGroupKey = BFL_SafeContextValue(contextData, "bflGroupActionKey")
	if DB and expectedGroupKey == nil then
		local account = BFL_SafeContextValue(contextData, "accountInfo")
		local note = BFL_SafeFieldValue(account, "note") or BFL_SafeFieldValue(friendData, "rawNote")
		expectedGroupKey = DB:GetTitleFriendGroupActionKey(friendUID, note)
	end

	rootDescription:CreateDivider()
	rootDescription:CreateTitle(L.MENU_TITLE)

	-- The user can change masking while this menu is open. Resolve again when
	-- launching a dialog without changing the identity captured by the menu.
	local function GetMenuDisplayName()
		local streamer = BFL.StreamerMode
		if isBNetMenu and streamer then
			local masked = streamer:GetFriendMenuLabel(friendData)
			if masked then return masked end
			if streamer:IsActive() or (not friendData and (streamer.maskBattleTag or streamer.maskRealID)) then
				return L.UNKNOWN
			end
		end
		return BFL_FirstSafeText(streamerDisplayName, contextName, battleTag)
	end
	local menuDisplayName = GetMenuDisplayName()
	local localTime = BFL:GetModule("FriendLocalTime")
	local timeKey = hasBFLFriend and localTime and localTime:IsEnabled() and localTime:GetKey(friendUID)
	if timeKey then
		rootDescription:CreateButton(L.MENU_FRIEND_LOCAL_TIME, function()
			local dialogs = BFL:GetInteractionModule("Dialogs")
			if dialogs then dialogs:ShowFriendLocalTime(timeKey, GetMenuDisplayName()) end
		end)
	end
	local nicknameKey = DB and DB:GetNicknameKey(friendUID, true)
	if nicknameKey and (expectedGroupKey == nil or nicknameKey == expectedGroupKey) then
		rootDescription:CreateButton(L.MENU_SET_NICKNAME, function()
			local nicknameLabel = GetMenuDisplayName()
			if not isBNetMenu and BFL.StreamerMode and BFL.StreamerMode:IsActive() then
				nicknameLabel = streamerDisplayName or L.UNKNOWN
			end
			StaticPopup_Show("BETTER_FRIENDLIST_SET_NICKNAME", nicknameLabel or "Friend", nil, {
				uid = friendUID,
				key = nicknameKey,
				nickname = DB:GetNickname(friendUID),
			})
		end)
	end

	local FriendTags = BFL:GetModule("FriendTags")
	local tagFriendData
	if hasBFLFriend and FriendTags then
		if not friendData and bnetIDAccount and FriendsList then
			local roster = FriendsList:GetFriendsForBackground()
			if roster then friendData = FindCachedBNetContact(roster, bnetIDAccount) end
		end

		tagFriendData = friendData or {
			uid = friendUID,
			type = (bnetIDAccount or (type(friendUID) == "string" and friendUID:match("^bnet_"))) and "bnet" or "wow",
			bnetAccountID = bnetIDAccount,
			battleTag = battleTag,
			name = contextName,
			accountName = menuDisplayName,
		}
		if tagFriendData and not tagFriendData.uid then
			tagFriendData.uid = friendUID
		end
	end

	local KnownCharacters = BFL:GetModule("KnownCharacters")
	if hasBFLFriend and KnownCharacters and not BFL:IsSecret(friendData) then
		KnownCharacters:PopulateMenu(rootDescription, friendData or {
			battleTag = battleTag, type = (BFL:IsSecret(bnetIDAccount) or bnetIDAccount ~= nil) and "bnet" or "wow", name = contextName,
		})
	end
	local ContactMemory = BFL:GetModule("ContactMemory")
	if hasBFLFriend then
		AppendContactNoteActions(ContactMemory, rootDescription, contextData, friendData, friendUID,
			GetMenuDisplayName, contextName, battleTag)
	end

	if hasBFLFriend and FriendTags and tagFriendData then
		FriendTags:PopulateMenu(
			rootDescription,
			tagFriendData,
			friendUID,
			menuDisplayName or contextName or battleTag,
			function()
				BFL:ForceRefreshFriendsList()
			end
		)
	end

	if bnetIDAccount and hasBFLFriend then
		if not friendData and FriendsList then
			local roster = FriendsList:GetFriendsForBackground()
			if roster then friendData = FindCachedBNetContact(roster, bnetIDAccount) end
		end

		if friendData and friendData.gameAccounts and #friendData.gameAccounts > 1 then
			local switchButton =
				rootDescription:CreateButton((L and L.MENU_SWITCH_GAME_ACCOUNT) or "Switch Game Account")

			if FriendsList and FriendsList.GetDisplayName then
				switchButton:CreateTitle(FriendsList:GetDisplayName(friendData))
			end

			local currentPrefID = FriendsList and FriendsList:GetPreferredGameAccountID(friendUID)

			local function IsSelected(gaID)
				if gaID == "default" then
					return currentPrefID == nil
				end
				return currentPrefID == gaID
			end

			local function SetSelected(gaID)
				if not FriendsList then
					return
				end
				if gaID == "default" then
					FriendsList:ClearPreferredGameAccount(friendUID)
				else
					FriendsList:SetPreferredGameAccount(friendUID, gaID)
				end
			end

			local defaultText = (L and L.MENU_DEFAULT_FOCUS) or "Default (Server)"
			switchButton:CreateRadio(defaultText, IsSelected, SetSelected, "default")

			switchButton:CreateDivider()

			for _, ga in ipairs(friendData.gameAccounts) do
				if
					ga.clientProgram ~= "App"
					and ga.clientProgram ~= "CLNT"
					and ga.clientProgram ~= "BSAp"
				then
					local isWoW = ga.clientProgram == (BNET_CLIENT_WOW or "WoW")
					local label
					if isWoW then
						local display = FriendsList
							and FriendsList.BuildAccountDisplay
							and FriendsList:BuildAccountDisplay(ga, friendData)
						label = display and (display.coloredName or display.text)
							or ga.characterName
							or "Unknown"
						local area = FriendsList:GetReadableInviteField(display and display.raw or ga, "areaName")
						if type(area) == "string" and area ~= "" then label = label .. " - " .. area end
					else
						label = ga.richPresence or ga.clientProgram or "Unknown"
					end

					label = BFL:GetClientEmbeddedIcon(ga.clientProgram, 16, ga.subIcon) .. label
					switchButton:CreateRadio(label, IsSelected, SetSelected, ga.gameAccountID)
				end
			end
		end
	end

	local groupsButton = rootDescription:CreateButton(L.MENU_GROUPS)

	BFL_AddGroupMembershipButtons(groupsButton, friendUID, nil, expectedGroupKey)
	if groupsButton.SetScrollMode then
		BFL.Compat.SetScrollableMenu(rootDescription, groupsButton, 300)
	end
end

local function AddRecentAllyOptions(owner, rootDescription, contextData, ownedMenuType)
	if not BFL_IsOwnMenuContext(contextData) then
		return
	end

	if not contextData or BFL:IsSecret(contextData.name) or not contextData.name then
		return
	end

	-- Check if already a friend (by GUID if available)
	local guid = contextData.guid
	if BFL:IsSecret(guid) then return end
	if guid then
		local friend = BFL.IsWoWFriend(guid)
		if BFL:IsSecret(friend) or friend then return end
	end

	local PreviewMode = BFL:GetModule("PreviewMode")
	if
		PreviewMode
		and PreviewMode.IsComponentEnabled
		and PreviewMode:IsComponentEnabled("recent_allies")
	then
		-- Preview data is synthetic and must never expose a live invite action.
		return
	end

	local inviteName = contextData.recentAllyData
		and contextData.recentAllyData.characterData
		and contextData.recentAllyData.characterData.fullName
		or contextData.name
	local function SendCharacterInvite()
		if BFL.AreTitleFriendsEnabled and BFL.AreTitleFriendsEnabled() and BFL.SendTitleFriendInviteByName then
			BFL.SendTitleFriendInviteByName(inviteName)
		else
			BFL.AddFriend(inviteName)
		end
	end

	local connected = BNFeaturesEnabledAndConnected and BNFeaturesEnabledAndConnected()
	if not BFL:IsSecret(connected) and connected then
		-- The native online UnitPopup already provides its own friend actions.
		if not ownedMenuType and not contextData.isOffline and UnitPopupAddRecentAllyTitleFriendButtonMixin
			and BFL.AreTitleFriendsEnabled() then return end
		local button = rootDescription:CreateButton(ADD_FRIEND)
		button:CreateButton(CHARACTER_FRIEND or "Character Friend", SendCharacterInvite)
		if ownedMenuType == "RECENT_ALLY" and SEND_BATTLETAG_REQUEST then
			local allies = BFL:GetModule("RecentAllies")
			if allies and allies:CanRequestBattleTag(owner, guid, inviteName) then
				button:CreateButton(SEND_BATTLETAG_REQUEST, function()
					allies:RequestBattleTag(owner, guid, inviteName)
				end)
			end
		end
	else
		rootDescription:CreateButton(ADD_FRIEND, SendCharacterInvite)
	end
end

local function BFL_GetContextFullName(contextData)
	return BFL.GetUnitPopupCharacterName(contextData)
end

local function BFL_HasFriendListContext(contextData)
	return contextData
		and contextData.friendsList ~= nil
		and (not BFL.CanUseWoWFriendList or BFL.CanUseWoWFriendList())
end

local function BFL_FindBNetFriendData(contextData)
	if not contextData or not contextData.bnetIDAccount then
		return nil, nil
	end
	local FriendsList = GetFriendsList()
	if not FriendsList or not FriendsList:GetFriendsForBackground() then
		return nil, FriendsList
	end
	for _, friend in ipairs(FriendsList:GetFriendsForBackground()) do
		if friend.type == "bnet" and friend.bnetAccountID == contextData.bnetIDAccount then
			return friend, FriendsList
		end
	end
	return nil, FriendsList
end

local function BFL_AddInviteButton(rootDescription, contextData, isBNet, isOffline, nativeInvite, verifiedFriend, nativeAccountID)
	if isOffline or not rootDescription or not contextData then return end
	if verifiedFriend and not contextData.bflFriendAction then return end

	if isBNet then
		local friendData, FriendsList
		if verifiedFriend then
			friendData, FriendsList = verifiedFriend, GetFriendsList()
		else
			friendData, FriendsList = BFL_FindBNetFriendData(contextData)
		end
		local accountEntries = friendData and FriendsList.GetInviteAccountEntries
			and FriendsList:GetInviteAccountEntries(friendData)
		local useVerifiedInvite = verifiedFriend and BFL.HasSecretValues
		if useVerifiedInvite and not nativeInvite and accountEntries and #accountEntries == 0 then
			local primary = FriendsList:GetReadableInviteField(contextData.accountInfo, "gameAccountInfo")
			local id = FriendsList:GetReadableInviteField(primary, "gameAccountID")
			local guid = FriendsList:GetReadableInviteField(primary, "playerGuid")
			local account = id and not BFL:IsSecret(primary.playerGuid)
				and FriendsList:GetLiveMenuInviteAccount({ gameAccountID = id, playerGuid = guid })
			if account then
				local entry = FriendsList:BuildAccountDisplay(account)
				entry.isInvitable = true
				accountEntries[1] = entry
			end
		end
		if friendData and ((accountEntries and #accountEntries > 0)
			or (friendData.invitableAccounts and #friendData.invitableAccounts > 0)) then
			local friendUID = FriendsList and FriendsList.GetFriendUID and FriendsList:GetFriendUID(friendData)
			local entries = {}

			for _, ga in ipairs(accountEntries or friendData.invitableAccounts) do
				local entry = accountEntries and ga or (FriendsList.BuildAccountDisplay and FriendsList:BuildAccountDisplay(ga))
				if entry then
					entry.inviteType = BFL_GetDisplayedInviteTypeSafe(entry.playerGuid)
					entry.inviteText = BFL_GetInviteButtonText(entry.inviteType)
					entries[#entries + 1] = entry
				end
			end

			local only = entries[1]
			if not only then return end
			if nativeInvite and #entries == 1 and not only.restrictionText
				and (not nativeAccountID or nativeAccountID == only.gameAccountID or not only.isInvitable)
			then
				return
			end

			local directInviteIdentity
			if useVerifiedInvite and BFL.IsRetail and not BFL.IsForever and not nativeInvite
				and #entries == 1 and friendData.totalGameAccounts == 1
			then
				directInviteIdentity = contextData.bflFriendAction
			end
			local function IsEnabled(entry)
				return entry.isInvitable ~= false and (not useVerifiedInvite or entry.inviteType ~= nil
					or (directInviteIdentity ~= nil and (entry.playerGuid == nil or entry.playerGuid == "")))
			end

			local function InviteEntry(entry)
				if not IsEnabled(entry) then return end
				if not BFL.FriendActions.ResolveInvitableGameAccount(contextData.bflFriendAction,
					entry.gameAccountID, entry.playerGuid) then return end
				local didInvite, reason
				if useVerifiedInvite then
					didInvite, reason = BFL_InvokeVerifiedMenuInvite(FriendsList, entry, directInviteIdentity)
				else
					didInvite, reason = BFL_InvokeBNetInviteOrRequest(entry)
				end
				if didInvite and friendUID and entry.gameAccountID and FriendsList.SetLastInvitedAccountID then
					FriendsList:SetLastInvitedAccountID(friendUID, entry.gameAccountID)
				elseif verifiedFriend and reason and UIErrorsFrame and UIErrorsFrame.AddExternalErrorMessage then
					UIErrorsFrame:AddExternalErrorMessage(reason)
				end
			end

			if #entries > 1 or nativeInvite then
				local inviteText = entries[1].inviteText
				local mixedInviteTypes = false
				for _, entry in ipairs(entries) do
					if entry.inviteText ~= inviteText then
						mixedInviteTypes = true
						break
					end
				end

				local title = mixedInviteTypes and (TRAVEL_PASS_INVITE or PARTY_INVITE or INVITE or "Invite")
					or (inviteText or BFL_GetInviteButtonText(nil))
				if nativeInvite then title = L.INVITE_ACCOUNT_PICKER_TITLE end
				local inviteMenu = rootDescription:CreateButton(title)
				for _, entry in ipairs(entries) do
					local label = entry.text or entry.name or UNKNOWN or "Unknown"
					if (nativeInvite or mixedInviteTypes) and entry.inviteText then
						label = entry.inviteText .. ": " .. label
					end
					BFL.CreateMenuButton(inviteMenu, label, function()
						InviteEntry(entry)
					end, { enabled = IsEnabled(entry), tooltip = entry.restrictionText })
				end
			else
				BFL.CreateMenuButton(rootDescription, only.inviteText, function()
					InviteEntry(only)
				end, { enabled = IsEnabled(only), tooltip = only.restrictionText })
			end
		end
		return
	end

	local fullName = BFL_GetContextFullName(contextData)
	if fullName and BFL.InviteUnit then
		local inviteType = BFL_GetDisplayedInviteTypeSafe(contextData.guid) or "INVITE"
		local buttonText = BFL_GetInviteButtonText(inviteType)

		rootDescription:CreateButton(buttonText, function()
			if verifiedFriend and not BFL.FriendActions.Resolve(contextData.bflFriendAction) then return end
			if verifiedFriend and BFL.HasSecretValues and InCombatLockdown() then return end
			if inviteType == "REQUEST_INVITE" or inviteType == "REQUEST_INVITE_CROSS_FACTION" then
				if BFL.RequestInviteFromUnit then
					BFL.RequestInviteFromUnit(fullName)
				end
			elseif BFL.InviteUnit then
				BFL.InviteUnit(fullName)
			end
		end)
	end
end

local function BFL_GetBNetAccountInfo(contextData)
	if not contextData or not contextData.bnetIDAccount then
		return nil
	end
	if contextData.accountInfo then
		return contextData.accountInfo
	end
	if C_BattleNet and C_BattleNet.GetAccountInfoByID then
		local accountInfo = C_BattleNet.GetAccountInfoByID(contextData.bnetIDAccount)
		contextData.accountInfo = accountInfo
		return accountInfo
	end
	return nil
end

local function BFL_GetBNetGameAccountInfo(contextData)
	local accountInfo = BFL_GetBNetAccountInfo(contextData)
	return accountInfo and accountInfo.gameAccountInfo or nil
end

local function BFL_GetContextGUID(contextData, isBNet)
	if not contextData then
		return nil
	end
	if contextData.guid then
		return contextData.guid
	end
	if isBNet then
		local gameAccountInfo = BFL_GetBNetGameAccountInfo(contextData)
		return gameAccountInfo and gameAccountInfo.playerGuid or nil
	end
	return nil
end

local function BFL_GetContextDisplayName(contextData, isBNet)
	if isBNet then
		local accountInfo = BFL_GetBNetAccountInfo(contextData)
		if accountInfo then
			local titleCustomName = nil
			if
				BFL.IsTitleFriend
				and BFL.IsTitleFriend(accountInfo)
				and BFL.AreTitleFriendCustomNamesEnabled
				and BFL.AreTitleFriendCustomNamesEnabled()
				and BFL.GetCustomTitleFriendName
			then
				titleCustomName = BFL.GetCustomTitleFriendName(contextData.bnetIDAccount)
			end
			return BFL_FirstSafeText(
				contextData.bfl_streamerDisplayName,
				titleCustomName,
				accountInfo.accountName,
				accountInfo.battleTag,
				contextData.battleTag,
				contextData.name
			)
		end
	end
	return BFL_FirstSafeText(contextData and contextData.bfl_streamerDisplayName, contextData and contextData.name)
end

local function BFL_GetContextPlayerLocation(contextData)
	if not contextData or not UnitPopupSharedUtil or not UnitPopupSharedUtil.TryCreatePlayerLocation then
		return nil
	end
	local ok, playerLocation = pcall(UnitPopupSharedUtil.TryCreatePlayerLocation, contextData)
	if ok then
		return playerLocation
	end
	return nil
end

local function BFL_IsValidReportLocation(playerLocation)
	if not playerLocation then
		return false
	end
	if UnitPopupSharedUtil and UnitPopupSharedUtil.IsValidPlayerLocation then
		local ok, valid = pcall(UnitPopupSharedUtil.IsValidPlayerLocation, playerLocation)
		return ok and valid
	end
	return playerLocation.IsValid and playerLocation:IsValid()
end

local function BFL_CanReportPlayer(playerLocation)
	if not BFL_IsValidReportLocation(playerLocation) then
		return false
	end
	if C_ReportSystem and C_ReportSystem.CanReportPlayer then
		local ok, canReport = pcall(C_ReportSystem.CanReportPlayer, playerLocation)
		return ok and canReport
	end
	return false
end

local function BFL_ShowReportFrame(contextData, reportType, isBNet)
	if not (ReportInfo and ReportInfo.CreateReportInfoFromType and ReportFrame and ReportFrame.InitiateReport) then
		return
	end
	local playerLocation = BFL_GetContextPlayerLocation(contextData)
	if not BFL_CanReportPlayer(playerLocation) then
		return
	end
	local reportInfo = ReportInfo:CreateReportInfoFromType(reportType)
	local fullName = BFL_GetContextFullName(contextData) or BFL_GetContextDisplayName(contextData, isBNet)
	ReportFrame:InitiateReport(reportInfo, fullName, playerLocation, isBNet and true or false)
end

local function BFL_AddPopoutChatButton(rootDescription, contextData)
	local chatType = contextData and contextData.chatType
	local chatTarget = contextData and contextData.chatTarget
	if not ((chatType == "WHISPER" or chatType == "BN_WHISPER") and chatTarget) then
		return
	end
	if FCFManager_GetNumDedicatedFrames and FCFManager_GetNumDedicatedFrames(chatType, chatTarget) ~= 0 then
		return
	end
	if FCF_OpenTemporaryWindow then
		rootDescription:CreateButton(MOVE_TO_WHISPER_WINDOW or "Move to Whisper Window", function()
			FCF_OpenTemporaryWindow(chatType, chatTarget, contextData.chatFrame, true)
		end)
	end
end

local function BFL_AddSetNoteButton(rootDescription, contextData, isBNet)
	if isBNet and contextData.bnetIDAccount then
		rootDescription:CreateButton(SET_NOTE or "Set Note", function()
			local titleNotes = BFL.TitleFriendNotes
			local expectedKey = contextData.bflGroupActionKey
			local account = expectedKey == nil and titleNotes and titleNotes:IsEnabled()
				and BFL_GetBNetAccountInfo(contextData)
			if titleNotes and (expectedKey ~= nil or (account and BFL.IsTitleFriend(account)))
			then
				if titleNotes:ShowEditor(contextData.bnetIDAccount,
					BFL_GetContextDisplayName(contextData, true), expectedKey) or type(expectedKey) == "string" then
					return
				end
			end
			if not FriendsFrame and C_AddOns and C_AddOns.LoadAddOn then
				pcall(C_AddOns.LoadAddOn, "Blizzard_FriendsFrame")
			end
			if FriendsFrame then
				FriendsFrame.NotesID = contextData.bnetIDAccount
				StaticPopup_Show("SET_BNFRIENDNOTE", BFL_GetContextDisplayName(contextData, true))
				if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE then
					PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
				end
			end
		end)
		return
	end

	local fullName = BFL_GetContextFullName(contextData)
	if fullName and BFL_HasFriendListContext(contextData) then
		rootDescription:CreateButton(SET_NOTE or "Set Note", function()
			if not FriendsFrame and C_AddOns and C_AddOns.LoadAddOn then
				pcall(C_AddOns.LoadAddOn, "Blizzard_FriendsFrame")
			end
			local friends = GetFriendsList()
			if not (FriendsFrame and friends) then
				return
			end

			local _, friendListName = friends:ResolveWoWFriendIndex(fullName)
			-- Blizzard's OnShow assumes its name lookup returns a record.
			if not friendListName or not friends:IsReadableInviteRecord(BFL.GetWoWFriendInfo(friendListName)) then
				return
			end

			FriendsFrame.NotesID = friendListName
			StaticPopup_Show("SET_FRIENDNOTE", friendListName)
			if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE then
				PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
			end
		end)
	end
end

local function BFL_GetPopupEditBox(dialog)
	if not dialog then
		return nil
	end
	if dialog.GetEditBox then
		return dialog:GetEditBox()
	end
	return dialog.editBox or dialog.EditBox
end

local function BFL_ShowSetCustomTitleFriendNamePopup(bnetIDAccount)
	if not (bnetIDAccount and BFL.SetCustomTitleFriendName) then
		return
	end

	if StaticPopupDialogs and StaticPopupDialogs["SET_CUSTOM_TITLE_FRIEND_NAME"] then
		StaticPopup_Show("SET_CUSTOM_TITLE_FRIEND_NAME", nil, nil, { bnetIDAccount = bnetIDAccount })
		return
	end

	if not StaticPopupDialogs then
		return
	end

	StaticPopupDialogs["BFL_SET_CUSTOM_TITLE_FRIEND_NAME"] = {
		text = SET_CUSTOM_TITLE_FRIEND_NAME or (L and L.TITLE_FRIEND_CUSTOM_NAME_PROMPT)
			or "Enter a custom name for this Title Friend.",
		button1 = ACCEPT,
		button2 = CANCEL,
		hasEditBox = 1,
		maxLetters = 20,
		countInvisibleLetters = true,
		editBoxWidth = 120,
		timeout = 0,
		exclusive = 1,
		whileDead = 1,
		hideOnEscape = 1,
		OnShow = function(dialog, data)
			local editBox = BFL_GetPopupEditBox(dialog)
			if not editBox then
				return
			end
			local currentCustomName = BFL.GetCustomTitleFriendName
				and data
				and BFL.GetCustomTitleFriendName(data.bnetIDAccount)
			if currentCustomName then
				editBox:SetText(currentCustomName)
			end
			editBox:SetFocus()
		end,
		OnAccept = function(dialog, data)
			local editBox = BFL_GetPopupEditBox(dialog)
			if editBox and data and data.bnetIDAccount then
				BFL.SetCustomTitleFriendName(data.bnetIDAccount, editBox:GetText())
			end
		end,
		OnHide = function(dialog)
			if ChatFrameUtil and ChatFrameUtil.FocusActiveWindow then
				ChatFrameUtil.FocusActiveWindow()
			end
			local editBox = BFL_GetPopupEditBox(dialog)
			if editBox then
				editBox:SetText("")
			end
		end,
		EditBoxOnEnterPressed = function(editBox, data)
			local dialog = editBox:GetParent()
			if data and data.bnetIDAccount then
				BFL.SetCustomTitleFriendName(data.bnetIDAccount, editBox:GetText())
			end
			if dialog then
				dialog:Hide()
			end
		end,
		EditBoxOnEscapePressed = StaticPopup_StandardEditBoxOnEscapePressed,
	}
	StaticPopup_Show("BFL_SET_CUSTOM_TITLE_FRIEND_NAME", nil, nil, { bnetIDAccount = bnetIDAccount })
end

local function BFL_AddSetCustomTitleFriendNameButton(rootDescription, contextData)
	if not (contextData and contextData.bnetIDAccount) then
		return
	end
	if
		not (
			BFL.AreTitleFriendsEnabled
			and BFL.AreTitleFriendsEnabled()
			and BFL.AreTitleFriendCustomNamesEnabled
			and BFL.AreTitleFriendCustomNamesEnabled()
		)
	then
		return
	end

	local accountInfo = BFL_GetBNetAccountInfo(contextData)
	if not (accountInfo and BFL.IsTitleFriend and BFL.IsTitleFriend(accountInfo)) then
		return
	end

	rootDescription:CreateButton(
		SOCIAL_UI_BATTLE_NET_TITLE_FRIEND_EDIT_NAME_BUTTON_LABEL
			or (L and L.MENU_SET_TITLE_FRIEND_NAME)
			or "Edit Title Friend Name",
		function()
			BFL_ShowSetCustomTitleFriendNamePopup(contextData.bnetIDAccount)
		end
	)
end

local function BFL_AddUpgradeTitleFriendButton(rootDescription, contextData)
	if not (contextData and contextData.bnetIDAccount
		and BFL.AreTitleFriendsEnabled and BFL.AreTitleFriendsEnabled()
		and BFL.SendBattleTagFriendInviteByID)
	then
		return
	end
	local accountInfo = BFL_GetBNetAccountInfo(contextData)
	if not (accountInfo and BFL.IsTitleFriend and BFL.IsTitleFriend(accountInfo)) then
		return
	end
	local createButton = BFL.CreateMenuButton or function(root, text, callback)
		return root:CreateButton(text, callback)
	end
	createButton(rootDescription, SEND_BATTLETAG_REQUEST or "Send BattleTag Request", function()
		BFL.SendBattleTagFriendInviteByID(contextData.bnetIDAccount, accountInfo.accountName)
	end)
end

local function BFL_AddRecentAllyNativeButtons(rootDescription, contextData)
	if not BFL.HasRecentAllies then
		return
	end

	local recentAllyData = contextData and contextData.recentAllyData
	if not recentAllyData or not recentAllyData.characterData then
		return
	end
	local guid = recentAllyData.characterData.guid

	if
		guid
		and C_RecentAllies
		and C_RecentAllies.CanSetRecentAllyNote
		and not (BFL.StreamerMode and BFL.StreamerMode:IsActive())
		and C_RecentAllies.CanSetRecentAllyNote(guid)
	then
		local characterData = recentAllyData.characterData
		local noteName = BFL.AreRegionalUniqueNamesEnabled
			and BFL.AreRegionalUniqueNamesEnabled()
			and characterData.fullName
			or characterData.name
		rootDescription:CreateButton(RECENT_ALLIES_MENU_BUTTON_LABEL_SET_NOTE or SET_NOTE or "Set Note", function()
			StaticPopup_Show(
				"SET_RECENT_ALLY_NOTE",
				noteName,
				nil,
				recentAllyData
			)
		end)
	end

	if guid and C_RecentAllies and C_RecentAllies.IsRecentAllyPinned and C_RecentAllies.SetRecentAllyPinned then
		local pinned = C_RecentAllies.IsRecentAllyPinned(guid)
		local label = pinned and (RECENT_ALLIES_MENU_BUTTON_LABEL_UNPIN or "Unpin")
			or (RECENT_ALLIES_MENU_BUTTON_LABEL_PIN or "Pin")
		rootDescription:CreateButton(label, function()
			C_RecentAllies.SetRecentAllyPinned(guid, not C_RecentAllies.IsRecentAllyPinned(guid))
		end)
	end
end

local function BFL_AddViewBNetFriendsButton(rootDescription, contextData)
	if not (contextData and contextData.bnetIDAccount and FriendsFriendsFrame_Show) then
		return
	end
	local accountInfo = BFL_GetBNetAccountInfo(contextData)
	if BFL.IsTitleFriend and BFL.IsTitleFriend(accountInfo) then
		return
	end
	if contextData and contextData.bnetIDAccount and FriendsFriendsFrame_Show then
		rootDescription:CreateButton(VIEW_FRIENDS_OF_FRIENDS or "View Friends", function()
			FriendsFriendsFrame_Show(contextData.bnetIDAccount)
		end)
	end
end

local function BFL_AddRafSummonButton(rootDescription, contextData, isBNet, isOffline)
	if
		isOffline
		or not (BFL.IsRAFSystemEnabled and BFL.IsRAFSystemEnabled())
		or not (C_RecruitAFriend and C_RecruitAFriend.IsRecruitAFriendLinked)
	then
		return
	end
	local guid = BFL_GetContextGUID(contextData, isBNet)
	if not guid or not C_RecruitAFriend.IsRecruitAFriendLinked(guid) then
		return
	end

	rootDescription:CreateButton(RAF_SUMMON or "Summon Friend", function()
		local fullName = BFL_GetContextFullName(contextData) or BFL_GetContextDisplayName(contextData, isBNet)
		C_RecruitAFriend.SummonFriend(guid, fullName)
	end)
end

local function BFL_AddViewHousesButton(rootDescription, contextData, isBNet)
	if not UNIT_VIEW_HOUSES then
		return
	end
	if not (isBNet or (contextData and (contextData.unit or contextData.isGuildMember))) then
		return
	end
	rootDescription:CreateButton(UNIT_VIEW_HOUSES, function()
		if BFL:IsActionRestricted() then
			return
		end
		if not HouseListFrame and C_AddOns and C_AddOns.LoadAddOn then
			pcall(C_AddOns.LoadAddOn, "Blizzard_HouseList")
		end
		if HouseListFrame and HouseListFrame.InitWithContextData then
			local playerName = BFL_GetContextFullName(contextData) or BFL_GetContextDisplayName(contextData, isBNet)
			local guid = BFL_GetContextGUID(contextData, isBNet)
			if ShowUIPanel then
				ShowUIPanel(HouseListFrame)
			end
			HouseListFrame:InitWithContextData(
				playerName,
				guid,
				isBNet and contextData.bnetIDAccount or nil,
				contextData and contextData.isGuildMember
			)
		end
	end)
end

local function BFL_AddFavoriteButton(rootDescription, contextData)
	if not (contextData and contextData.bflFriendAction and contextData.bnetIDAccount and BNSetFriendFavoriteFlag) then
		return
	end
	local accountInfo = BFL_GetBNetAccountInfo(contextData)
	if not BFL.FriendNotes.IsReadableTable(accountInfo) then
		return
	end
	local isFavorite = accountInfo.isFavorite
	if BFL:IsSecret(isFavorite) then return end
	local identity = contextData.bflFriendAction
	rootDescription:CreateButton(
		isFavorite and (REMOVE_FAVORITE_STATUS or "Remove Favorite") or (ADD_FAVORITE_STATUS or "Add Favorite"),
		function()
			if contextData.bfl_gamepad and BFL:IsActionRestricted() then return end
			local current = BFL.FriendActions.Resolve(identity)
			if not current or BFL:IsSecret(current.isFavorite) or current.isFavorite ~= isFavorite then return end
			BNSetFriendFavoriteFlag(identity.id, not isFavorite)
			if not isFavorite then
				local hints = BFL:GetModule("FavoriteHints")
				if hints then hints:OnAdded() end
			end
		end
	)
end

local function BFL_ShowRemoveWoWFriendPrompt(fullName, identity)
	local friends = GetFriendsList()
	local _, friendListName
	if friends and BFL.FriendActions.Resolve(identity) then
		_, friendListName = friends:ResolveWoWFriendIndex(fullName)
	end
	if not friendListName then
		if UIErrorsFrame then
			UIErrorsFrame:AddExternalErrorMessage(ERR_FRIEND_NOT_FOUND)
		end
		return
	end

	local ok, text = pcall(string.format, CONFIRM_REMOVE_WOW_FRIEND or L.DIALOG_REMOVE_FRIEND_CONFIRMATION, friendListName)
	local prompt = ok and text or friendListName

	StaticPopupDialogs["BFL_CONFIRM_REMOVE_WOW_FRIEND"] = {
		text = "%s",
		button1 = ACCEPT,
		button2 = CANCEL,
		OnAccept = function(_, target)
			local current = BFL.FriendActions.Resolve(target)
			if not (current and BFL.RemoveFriend and BFL.RemoveFriend(current.name)) and UIErrorsFrame then
				UIErrorsFrame:AddExternalErrorMessage(ERR_FRIEND_NOT_FOUND)
			end
		end,
		timeout = 0,
		whileDead = 1,
		hideOnEscape = 1,
		preferredIndex = 3,
	}
	StaticPopup_Show("BFL_CONFIRM_REMOVE_WOW_FRIEND", prompt, nil, identity)
end

local function BFL_AddRemoveFriendButton(rootDescription, contextData, isBNet, nativeButton)
	local createButton = BFL.CreateMenuButton or function(root, text, callback)
		return root:CreateButton(text, callback)
	end
	if nativeButton and nativeButton.SetResponder then
		createButton = function(_, _, callback) nativeButton:SetResponder(callback) end
	end
	local identity = contextData.bflFriendAction
	if isBNet then
		if not identity or not contextData.bnetIDAccount then
			if nativeButton and nativeButton.SetCanSelect then
				nativeButton:SetCanSelect(function() return false end)
			end
			return
		end
		createButton(rootDescription, BNET_REMOVE_FRIEND or REMOVE_FRIEND or "Remove Friend", function()
			local accountInfo = BFL.FriendActions.Resolve(identity)
			if not accountInfo then return end
			local displayName = BFL_GetContextDisplayName(contextData, true)
			local prompt = BFL.GetBNetRemoveFriendPrompt(accountInfo, displayName)
			if prompt then
				StaticPopupDialogs.BFL_CONFIRM_REMOVE_BN_FRIEND = {
					text = "%s", button1 = ACCEPT, button2 = CANCEL, timeout = 0, whileDead = 1, hideOnEscape = 1,
					OnAccept = function(_, target)
						if BFL.FriendActions.Resolve(target) and BNRemoveFriend then BNRemoveFriend(target.id) end
					end,
				}
				StaticPopup_Show("BFL_CONFIRM_REMOVE_BN_FRIEND", prompt, nil, identity)
			end
		end, { destructive = true })
		return
	end

	local fullName = BFL_GetContextFullName(contextData)
	if fullName and BFL_HasFriendListContext(contextData) then
		createButton(rootDescription, REMOVE_FRIEND or "Remove Friend", function()
			BFL_ShowRemoveWoWFriendPrompt(fullName, identity)
		end, { destructive = true })
	end
end

local function BFL_AddIgnoreOrBlockButton(rootDescription, contextData, isBNet)
	if isBNet then
		local function CanBlockAccount()
			local accountInfo
			if C_BattleNet and C_BattleNet.GetAccountInfoByID then
				local ok, info = pcall(C_BattleNet.GetAccountInfoByID, contextData.bnetIDAccount)
				accountInfo = ok and info or nil
			else
				accountInfo = BFL_GetBNetAccountInfo(contextData)
			end
			return BFL.CanBlockBNetAccount(accountInfo)
		end
		if not contextData.bnetIDAccount
			or not BFL.CanSetBNetBlocked
			or not BFL.CanSetBNetBlocked()
			or not CanBlockAccount()
		then
			return
		end
		local createButton = BFL.CreateMenuButton or function(root, text, callback)
			return root:CreateButton(text, callback)
		end
		createButton(rootDescription, BN_BLOCK_FRIEND or BLOCK_COMMUNICATION or IGNORE or "Block", function()
			if not CanBlockAccount() then return end
			local displayName = BFL_GetContextDisplayName(contextData, true)
			local prompt = displayName
			if BLOCK_FRIEND_CONFIRMATION then
				local ok, text = pcall(string.format, BLOCK_FRIEND_CONFIRMATION, displayName)
				if ok then
					prompt = text
				end
			end
			StaticPopupDialogs["BFL_CONFIRM_BLOCK_BNET_FRIEND"] = {
				text = "%s",
				button1 = ACCEPT,
				button2 = CANCEL,
				OnAccept = function()
					if CanBlockAccount() then
						BFL.SetBNetBlocked(contextData.bnetIDAccount, true)
					end
				end,
				timeout = 0,
				whileDead = 1,
				hideOnEscape = 1,
				preferredIndex = 3,
			}
			StaticPopup_Show("BFL_CONFIRM_BLOCK_BNET_FRIEND", prompt)
		end, { destructive = true })
		return
	end

	local fullName = BFL_GetContextFullName(contextData)
	if fullName and C_FriendList and C_FriendList.AddOrDelIgnore then
		local playerFullName = BFL.GetUnmodifiedUnitFullName
			and BFL.GetUnmodifiedUnitFullName("player")
			or UnitNameUnmodified("player")
		if fullName == playerFullName then
			return
		end
		local label = C_FriendList.IsOnIgnoredList and C_FriendList.IsOnIgnoredList(fullName) and IGNORE_REMOVE
			or IGNORE
			or "Ignore"
		rootDescription:CreateButton(label, function()
			C_FriendList.AddOrDelIgnore(fullName)
		end)
	end
end

local function BFL_AddDeleteCommunityMessageButton(rootDescription, contextData)
	if
		not (
			contextData
			and contextData.communityClubID
			and contextData.communityStreamID
			and contextData.communityEpoch
			and contextData.communityPosition
			and C_Club
			and C_Club.DestroyMessage
		)
	then
		return
	end

	local canDestroy = true
	if C_Club.GetMessageInfo and C_Club.GetClubPrivileges then
		local messageId = { epoch = contextData.communityEpoch, position = contextData.communityPosition }
		local messageInfo = C_Club.GetMessageInfo(
			contextData.communityClubID,
			contextData.communityStreamID,
			messageId
		)
		local privileges = C_Club.GetClubPrivileges(contextData.communityClubID)
		if not messageInfo or messageInfo.destroyed or not privileges then
			canDestroy = false
		elseif messageInfo.author and messageInfo.author.isSelf then
			canDestroy = privileges.canDestroyOwnMessage
		else
			canDestroy = privileges.canDestroyOtherMessage
		end
	end
	if not canDestroy then
		return
	end

	rootDescription:CreateButton(COMMUNITY_MESSAGE_DROP_DOWN_DELETE or DELETE or "Delete", function()
		C_Club.DestroyMessage(contextData.communityClubID, contextData.communityStreamID, {
			epoch = contextData.communityEpoch,
			position = contextData.communityPosition,
		})
	end)
end

local function BFL_AddReportButtons(rootDescription, contextData, isBNet, isRecentAlly)
	local playerLocation = BFL_GetContextPlayerLocation(contextData)
	if not BFL_CanReportPlayer(playerLocation) then
		return
	end
	local isChatLocation = playerLocation
		and ((playerLocation.IsChatLineID and playerLocation:IsChatLineID())
			or (playerLocation.IsCommunityData and playerLocation:IsCommunityData()))

	if isChatLocation and Enum and Enum.ReportType and Enum.ReportType.Chat then
		rootDescription:CreateButton(REPORT_CHAT or "Report Chat", function()
			BFL_ShowReportFrame(contextData, Enum.ReportType.Chat, isBNet)
		end)
	elseif Enum and Enum.ReportType then
		local reportType = isRecentAlly and Enum.ReportType.RecentAlly or Enum.ReportType.Friend
		if reportType then
			rootDescription:CreateButton(REPORT_IN_WORLD_PLAYER or REPORT_PLAYER or "Report Player", function()
				BFL_ShowReportFrame(contextData, reportType, isBNet)
			end)
		end
	end
end

local function BFL_AddPvpReportAfkButton(rootDescription, contextData)
	if not (Enum and Enum.ReportType and Enum.ReportType.PvP) then
		return
	end
	local fullName = BFL_GetContextFullName(contextData)
	local playerFullName = BFL.GetUnmodifiedUnitFullName
		and BFL.GetUnmodifiedUnitFullName("player")
		or UnitNameUnmodified("player")
	if not fullName or fullName == playerFullName then
		return
	end
	local canShow = false
	if UnitInBattleground and UnitInBattleground(fullName) then
		canShow = true
	elseif IsInActiveWorldPVP and IsInActiveWorldPVP(fullName) then
		canShow = true
	end
	if canShow then
		rootDescription:CreateButton(PVP_REPORT_AFK or "Report AFK", function()
			BFL_ShowReportFrame(contextData, Enum.ReportType.PvP, false)
		end)
	end
end

function BFL:OpenBetterFriendlistContextMenu(button, menuType, contextData, name, verifiedFriend, isBroker)
	local createContextMenu = BFL.CreateContextMenu
	if not (createContextMenu and contextData) then
		return false
	end

	contextData.bflOrigin = ADDON_NAME
	local owner = button
	if not owner and GetMouseFoci then
		local mouseFoci = GetMouseFoci()
		owner = mouseFoci and mouseFoci[1]
	end
	if not owner and GetMouseFocus then
		owner = GetMouseFocus()
	end
	owner = owner or UIParent

	local MenuBridge = BFL:GetModule("MenuBridge")
	if MenuBridge and MenuBridge.WarmUpLazyModifiers then
		MenuBridge:WarmUpLazyModifiers(owner)
	end

	local isBNet = menuType == "BN_FRIEND" or menuType == "BN_FRIEND_OFFLINE" or contextData.bnetIDAccount
	local isOffline = menuType == "BN_FRIEND_OFFLINE"
		or menuType == "FRIEND_OFFLINE"
		or menuType == "RECENT_ALLY_OFFLINE"
		or contextData.isOffline
	local isRecentAlly = menuType == "RECENT_ALLY" or menuType == "RECENT_ALLY_OFFLINE"
	local isFriendMenu = menuType == "BN_FRIEND"
		or menuType == "BN_FRIEND_OFFLINE"
		or menuType == "FRIEND"
		or menuType == "FRIEND_OFFLINE"
	local menuTypeWrapper = contextData.bflWhoPlayerMenu and "WHO" or nil

	createContextMenu(owner, function(ownerRegion, rootDescription)
		local title = BFL_FirstSafeText(contextData.bfl_streamerDisplayName, name, contextData.name)
		rootDescription:CreateTitle(title)

		BFL_AddPopoutChatButton(rootDescription, contextData)

		if isFriendMenu then
			BFL_AddSetNoteButton(rootDescription, contextData, isBNet)
			if isBNet then
				BFL_AddSetCustomTitleFriendNameButton(rootDescription, contextData)
				BFL_AddUpgradeTitleFriendButton(rootDescription, contextData)
			end
		end
		if isRecentAlly then
			BFL_AddRecentAllyNativeButtons(rootDescription, contextData)
		end
		if isBNet and isFriendMenu then
			BFL_AddViewBNetFriendsButton(rootDescription, contextData)
		end

		rootDescription:QueueDivider(true)
		rootDescription:QueueTitle(UNIT_FRAME_DROPDOWN_SUBSECTION_TITLE_INTERACT or "Interact")

		BFL_AddRafSummonButton(rootDescription, contextData, isBNet, isOffline)

		local friendMenu = BFL:GetModule("NativeFriendMenu")
		if friendMenu then
			if verifiedFriend then
				friendMenu:AddFriendWhisperMenuItem(rootDescription, verifiedFriend, isBroker, WHISPER or "Whisper",
					contextData.bflFriendAction)
			elseif not isBNet and not isOffline and (menuTypeWrapper == "WHO" or isRecentAlly or not isFriendMenu) then
				friendMenu:AddCharacterWhisperMenuItem(rootDescription, BFL_GetContextFullName(contextData), WHISPER or "Whisper")
			end
		end

		if not isOffline then
			BFL_AddInviteButton(rootDescription, contextData, isBNet, isOffline, nil, verifiedFriend)
		end

		BFL_AddViewHousesButton(rootDescription, contextData, isBNet)

		rootDescription:QueueDivider(true)
		rootDescription:QueueTitle(UNIT_FRAME_DROPDOWN_SUBSECTION_TITLE_OTHER or "Other")

		BFL_AddDeleteCommunityMessageButton(rootDescription, contextData)
		if isBNet and isFriendMenu then
			BFL_AddFavoriteButton(rootDescription, contextData)
		end
		if isBNet then
			if isFriendMenu then
				BFL_AddIgnoreOrBlockButton(rootDescription, contextData, true)
			end
		else
			BFL_AddIgnoreOrBlockButton(rootDescription, contextData, false)
		end
		if isFriendMenu then
			BFL_AddRemoveFriendButton(rootDescription, contextData, isBNet)
		end
		BFL_AddReportButtons(rootDescription, contextData, isBNet, isRecentAlly)
		if not isBNet then
			BFL_AddPvpReportAfkButton(rootDescription, contextData)
		end

		rootDescription:CreateButton(
			(L and L.MENU_COPY_CHARACTER_NAME) or COPY_CHARACTER_NAME or "Copy Character Name",
			BFL_BuildCopyNameHandler(contextData, menuTypeWrapper)
		)

		if isRecentAlly then
			AddRecentAllyOptions(ownerRegion, rootDescription, contextData, menuType)
		end

		if isFriendMenu then
			AddGroupsToFriendMenu(ownerRegion, rootDescription, contextData, verifiedFriend, isBNet)
		end

		if MenuBridge and MenuBridge.PopulateMenu then
			MenuBridge:PopulateMenu(ownerRegion, rootDescription, contextData, menuType)
		end
	end)

	return true
end

local function BFL_CreateFriendMenuContext(row, friend, isBNet)
	local friends = GetFriendsList()
	local function Read(record, key)
		return friends:GetReadableInviteField(record, key)
	end
	local index = Read(friend, "index")
	local connected = Read(friend, "connected")
	local context = {
		name = Read(friend, "fullName") or Read(friend, "name"),
		guid = Read(friend, "guid"),
		uid = friends:GetFriendUID(friend),
		index = index,
		friendsIndex = index,
		friendsList = isBNet or index,
		isOffline = connected == false,
		ownerFrame = row,
	}
	if isBNet then
		context.bnetIDAccount = Read(friend, "bnetAccountID")
		context.battleTag = Read(friend, "battleTag")
		context.name = BFL_FirstSafeText(Read(friend, "accountName"), context.battleTag, Read(friend, "name"))
		local account = Read(friend, "accountInfo")
		local gameAccount = Read(friend, "gameAccountInfo") or Read(account, "gameAccountInfo")
		context.accountInfo = {
			bnetAccountID = context.bnetIDAccount,
			battleTag = context.battleTag,
			accountName = context.name,
			friendLevel = Read(friend, "friendLevel") or Read(account, "friendLevel"),
			isFavorite = Read(friend, "isFavorite") == true or Read(account, "isFavorite") == true,
			isFriend = true,
			gameAccountInfo = gameAccount,
		}
		context.guid = Read(gameAccount, "playerGuid")
		local db = BFL:GetModule("DB")
		if row and row.bflGroupActionUID then
			if row.bflGroupActionUID == context.uid then
				context.bflGroupActionKey = row.bflGroupActionKey
			else
				context.bflGroupActionKey = false
			end
		elseif db then
			context.bflGroupActionKey = db:GetTitleFriendGroupActionKey(context.uid,
				Read(friend, "rawNote") or Read(account, "note"))
		end
	end
	if row and row.bflGroupActionUID then
		if row.bflGroupActionUID == context.uid then context.bflFriendAction = row.bflFriendAction or false end
	else
		context.bflFriendAction = BFL.FriendActions.Capture(friend, context.bflGroupActionKey)
	end
	local streamer = BFL.StreamerMode
	if streamer then
		context.bfl_streamerDisplayName = streamer:GetFriendMenuLabel(friend)
		if not context.bfl_streamerDisplayName and streamer:IsActive() then
			context.bfl_streamerDisplayName = BFL_FirstSafeText(Read(friend, "characterName"), not isBNet and context.name, BFL.L.UNKNOWN)
		end
	end
	return context
end

if BFL.IsForever then
	function BFL:GetGamepadFriendActions(row, friend)
		local friends = GetFriendsList()
		local isBNet = friends:GetReadableInviteField(friend, "type") == "bnet"
		local context = BFL_CreateFriendMenuContext(row, friend, isBNet)
		local items = {}
		local menu = {}
		function menu:CreateButton(label, handler)
			items[#items + 1] = { text = label, notCheckable = true, func = handler }
		end

		if isBNet and context.bnetIDAccount and C_BattleNet and C_BattleNet.GetAccountInfoByID then
			local live = C_BattleNet.GetAccountInfoByID(context.bnetIDAccount)
			if friends:GetReadableInviteField(live, "isFriend") == true then
				local favorite = friends:GetReadableInviteField(live, "isFavorite")
				-- The favorite helper reads only this verified, current flag.
				if type(favorite) == "boolean" then
					BFL_AddFavoriteButton(menu, {
						bnetIDAccount = context.bnetIDAccount,
						accountInfo = { isFavorite = favorite },
						bflFriendAction = context.bflFriendAction,
						bfl_gamepad = true,
					})
				end
			end
		end
		local dialogs = BFL:GetModule("Dialogs")
		if dialogs and ((isBNet and context.bnetIDAccount) or (not isBNet and context.name)) then
			menu:CreateButton(SET_NOTE, function()
				if not BFL.FriendActions.Resolve(context.bflFriendAction) then return end
				local name = context.bfl_streamerDisplayName or BFL_GetContextDisplayName(context, isBNet)
				dialogs:ShowGamepadFriendNote(context.name, context.bnetIDAccount, name or L.UNKNOWN, context.bflGroupActionKey)
			end)
		end
		if context.uid then
			local groups = {}
			local groupMenu = {
				CreateButton = function(_, label, handler)
					groups[#groups + 1] = { text = label, notCheckable = true, func = handler }
				end,
				CreateCheckbox = function(_, label, checked, handler)
					groups[#groups + 1] = { text = label, checked = checked, func = handler, keepShownOnClick = true }
				end,
				CreateDivider = function() end,
			}
			BFL_AddGroupMembershipButtons(groupMenu, context.uid, true, context.bflGroupActionKey)
			items[#items + 1] = { text = L.MENU_GROUPS, notCheckable = true, menuList = groups }
		end
		return items, context.uid
	end
end

function BFL:OpenFriendMenuFallback(row, friend, isBroker)
	local friends = GetFriendsList()
	if not friends or not friends:IsReadableInviteRecord(friend) then return end
	local friendType = friends:GetReadableInviteField(friend, "type")
	if friendType ~= "bnet" and friendType ~= "wow" then return end
	local isBNet = friendType == "bnet"
	local context = BFL_CreateFriendMenuContext(row, friend, isBNet)
	local menuType = isBNet and "BN_FRIEND" or "FRIEND"
	if context.isOffline then menuType = menuType .. "_OFFLINE" end
	return self:OpenBetterFriendlistContextMenu(row, menuType, context, context.name, friend, isBroker)
end

-- Extend the native menu using BFL's own context, separate from Whisper.
local function BFL_AddNativeFriendMenu(root, tag, row, friend, isBNet, nativeContext)
	local context = BFL_CreateFriendMenuContext(row, friend, isBNet)

	local elements = {}
	for _, element in root:EnumerateElementDescriptions() do
		local label = BFL.Compat.GetMenuElementText(element)
		if not BFL:IsSecret(label) and type(label) == "string" then elements[label] = element end
	end

	local invite = elements[PARTY_INVITE] or elements[REQUEST_INVITE] or elements[SUGGEST_INVITE]
		or elements[TRAVEL_PASS_INVITE_CROSS_FACTION] or elements[TRAVEL_PASS_INVITE] or elements[INVITE]
	if isBNet or not invite then
		local friends = GetFriendsList()
		local account = friends:GetReadableInviteField(nativeContext, "accountInfo")
		local gameAccount = friends:GetReadableInviteField(account, "gameAccountInfo")
		local nativeAccountID = friends:GetReadableInviteField(gameAccount, "gameAccountID")
		local nativeGUID = friends:GetReadableInviteField(gameAccount, "playerGuid")
		if invite and invite.SetCanSelect then
			invite:SetCanSelect(function()
				return BFL.FriendActions.ResolveInvitableGameAccount(context.bflFriendAction, nativeAccountID, nativeGUID) ~= nil
			end)
		end
		BFL_AddInviteButton(root, context, isBNet, context.isOffline, invite, friend, nativeAccountID)
	end
	for _, label in pairs({ WHISPER, ADD_FAVORITE_STATUS, REMOVE_FAVORITE_STATUS }) do
		local action = elements[label]
		if action and action.SetCanSelect then
			action:SetCanSelect(function() return BFL.FriendActions.Resolve(context.bflFriendAction) ~= nil end)
		end
	end
	if invite and not isBNet and invite.SetCanSelect then
		invite:SetCanSelect(function() return BFL.FriendActions.Resolve(context.bflFriendAction) ~= nil end)
	end

	local titleNotes = BFL.TitleFriendNotes
	local noteButton = elements[SET_NOTE]
	if noteButton and titleNotes and titleNotes:IsEnabled() and BFL.IsTitleFriend(context.accountInfo) then
		noteButton:SetResponder(function()
			titleNotes:ShowEditor(context.bnetIDAccount, BFL_GetContextDisplayName(context, true), context.bflGroupActionKey)
		end)
	end

	-- Blizzard omits list-only entries from player-link menus. Reuse the BFL
	-- actions for missing labels and let existing native actions keep their handlers.
	local missing = {}
	local function Add(method, label, ...)
		if elements[label] then return elements[label] end
		local element = method(root, label, ...)
		elements[label] = element
		return element
	end
	function missing:CreateButton(label, ...)
		return Add(root.CreateButton, label, ...)
	end
	if root.CreateRedHighlightButton then
		function missing:CreateRedHighlightButton(label, ...)
			return Add(root.CreateRedHighlightButton, label, ...)
		end
	end
	BFL_AddSetNoteButton(missing, context, isBNet)
	if isBNet then
		BFL_AddSetCustomTitleFriendNameButton(missing, context)
		BFL_AddUpgradeTitleFriendButton(missing, context)
		BFL_AddViewBNetFriendsButton(missing, context)
		BFL_AddFavoriteButton(missing, context)
	end
	BFL_AddRafSummonButton(missing, context, isBNet, context.isOffline)
	BFL_AddViewHousesButton(missing, context, isBNet)
	BFL_AddIgnoreOrBlockButton(missing, context, isBNet)
	BFL_AddRemoveFriendButton(missing, context, isBNet, elements[BNET_REMOVE_FRIEND] or elements[REMOVE_FRIEND])
	BFL_AddReportButtons(missing, context, isBNet, false)
	if not isBNet then BFL_AddPvpReportAfkButton(missing, context) end
	BFL_ReplaceCopyNameButton(row, root, context, nil, true)
	AddGroupsToFriendMenu(row, root, context, friend, isBNet)

	local bridge = BFL:GetModule("MenuBridge")
	if bridge then
		local menuType = isBNet and "BN_FRIEND" or "FRIEND"
		if context.isOffline then menuType = menuType .. "_OFFLINE" end
		bridge:PopulateMenu(row, root, context, menuType, tag, nativeContext)
	end
end

BFL.NativeMenuActions = {
	AddGroupsToFriendMenu = AddGroupsToFriendMenu,
	AddRecentAllyOptions = AddRecentAllyOptions,
	AddNativeFriendMenu = BFL_AddNativeFriendMenu,
	ReplaceCopyNameButton = BFL_ReplaceCopyNameButton,
	ReplaceInviteButton = BFL_ReplaceInviteButton,
}
