-- Modules/MenuSystem.lua
-- Context Menu System Module
-- Manages context menus for friends, groups, and other UI elements

local ADDON_NAME, BFL = ...

-- Register Module
local MenuSystem = BFL:RegisterModule("MenuSystem", {})

-- ========================================
-- Module Dependencies
-- ========================================

-- No direct dependencies, uses global WoW API

-- ========================================
-- Local Variables
-- ========================================

-- Flag for WHO player menu filtering
local isWhoPlayerMenu = false

-- ========================================
-- Public API
-- ========================================

-- Initialize (called from ADDON_LOADED)
function MenuSystem:Initialize()
	-- Define StaticPopup for Nicknames
	StaticPopupDialogs["BETTER_FRIENDLIST_SET_NICKNAME"] = {
		text = BFL.L.MENU_SET_NICKNAME_FMT,
		button1 = ACCEPT,
		button2 = CANCEL,
		hasEditBox = true,
		OnShow = function(self, data)
			self.EditBox:SetText(data.nickname or "")
			self.EditBox:SetFocus()
		end,
		OnAccept = function(self, data)
			local text = self.EditBox:GetText()
			local DB = BFL:GetModule("DB")
			if DB and DB:SetNickname(data.uid, text, data.key) ~= false then
				BFL:ForceRefreshFriendsList()
				local hints = BFL:GetInteractionModule("NicknameHints")
				if hints then hints:OnNicknameSaved(text, data.nickname, "friends", data.uid) end
			end
		end,
		EditBoxOnEnterPressed = function(self, data)
			local text = self:GetText()
			local DB = BFL:GetModule("DB")
			if DB and DB:SetNickname(data.uid, text, data.key) ~= false then
				BFL:ForceRefreshFriendsList()
				local hints = BFL:GetInteractionModule("NicknameHints")
				if hints then hints:OnNicknameSaved(text, data.nickname, "friends", data.uid) end
			end
			self:GetParent():Hide()
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
end

-- Open context menu for a friend
-- For BNet: friendID = bnetIDAccount, extraData = {name, battleTag, connected}
-- For WoW: friendID = friendIndex, extraData = {name, connected}
function MenuSystem:OpenFriendMenu(button, friendType, friendID, extraData)
	if not button or not friendType then
		return
	end

	extraData = extraData or {}
	local menuType
	local contextData

	if friendType == "BN" then
		-- Determine if online or offline
		local connected = extraData.connected
		if connected == nil then
			connected = true
		end -- Default to online

		menuType = connected and "BN_FRIEND" or "BN_FRIEND_OFFLINE"

		-- BNet friends need full contextData like BetterFriendsList_ShowBNDropdown
		contextData = {
			ownerFrame = extraData.ownerFrame or button,
			name = extraData.name or "",
			friendsList = extraData.index, -- Use numeric index if available (restores behavior from BetterFriendlist.lua)
			bnetIDAccount = friendID,
			battleTag = extraData.battleTag,
			accountInfo = extraData.accountInfo,
			friendLevel = extraData.friendLevel or (extraData.accountInfo and extraData.accountInfo.friendLevel),
			uid = friendID, -- For Nickname
		}
	else
		-- WoW friends
		local connected = extraData.connected
		if connected == nil then
			connected = true
		end

		menuType = connected and "FRIEND" or "FRIEND_OFFLINE"

		-- Get name from extraData or look up by index
		local name = extraData.name
		if not name and type(friendID) == "number" then
			local friendInfo = BFL.GetWoWFriendInfoByIndex(friendID)
			name = friendInfo and friendInfo.name or ""
		end

		contextData = {
			ownerFrame = extraData.ownerFrame or button,
			name = name or "",
			friendsList = (type(friendID) == "number") and friendID or true, -- RIO Fix
			uid = name, -- For Nickname (WoW friends use name as UID)
			index = (type(friendID) == "number") and friendID or nil,
			friendsIndex = (type(friendID) == "number") and friendID or nil,
		}
	end

	-- Use compatibility wrapper for Classic support
	BFL.OpenContextMenu(button, menuType, contextData, contextData.name)
end

-- Open context menu for a group
function MenuSystem:OpenGroupMenu(button, groupData)
	if not button or not groupData then
		return
	end

	-- For now, groups don't have special context menus
	-- This can be extended later with group management options
end

-- Set WHO player menu flag
function MenuSystem:SetWhoPlayerMenuFlag(value)
	isWhoPlayerMenu = value
	-- Store in global for backwards compatibility
	_G.BetterFriendlist_IsWhoPlayerMenu = value
end

-- Get WHO player menu flag
function MenuSystem:GetWhoPlayerMenuFlag()
	return isWhoPlayerMenu
end

-- Open context menu for WHO player
function MenuSystem:OpenWhoPlayerMenu(button, whoInfo)
	if not button or not whoInfo then
		return
	end

	-- Set flag to indicate this is a WHO player menu
	self:SetWhoPlayerMenuFlag(true)

	-- Strip trailing dash from name (WoW API bug)
	local cleanName = whoInfo.fullName
	if cleanName then
		cleanName = cleanName:gsub("%-$", "")
	end

	-- IMPORTANT: Also clean the regular name field
	local cleanShortName = whoInfo.name
	if cleanShortName then
		cleanShortName = cleanShortName:gsub("%-$", "")
	end


	-- Forever uses the same visual separator for surnames that other clients
	-- use for realms. The compatibility helper only returns a second value when
	-- it is an actual realm, preserving regional-unique full names intact.
	local serverName = nil
	if cleanName and BFL.SplitPlayerName then
		cleanName, serverName = BFL.SplitPlayerName(cleanName)
	elseif cleanName and cleanName:find("-") then
		cleanName, serverName = cleanName:match("^(.-)%-(.+)$")
	end

	local contextData = {
		ownerFrame = button,
		name = cleanName or cleanShortName,
		server = serverName, -- Only set if cross-realm, otherwise nil
		guid = whoInfo.guid,
		bflWhoPlayerMenu = true,
	}

	-- Use FRIEND menu as base (compatibility wrapper for Classic)
	BFL.OpenContextMenu(button, "FRIEND", contextData, contextData.name)

	-- Clear flag immediately after opening
	self:SetWhoPlayerMenuFlag(false)
end

-- Open context menu for a guild member (from Guild Tab)
function MenuSystem:ShowGuildMemberMenu(button, member)
	if not button or not member then return end

	local GuildActions = BFL:GetModule("GuildActions")
	if GuildActions and GuildActions.ShowMemberMenu and GuildActions:ShowMemberMenu(button, member, "BFL_GuildMemberDropdown") then
		return true
	end

	if BFL.DebugPrint then
		BFL:DebugPrint("Guild member menu unavailable: GuildActions or menu API missing")
	end
	return false
end
