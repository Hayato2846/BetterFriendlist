-- Modules/ContactMemory.lua
-- Local private notes for friends and ignored contacts.

local ADDON_NAME, BFL = ...

local ContactMemory = BFL:RegisterModule("ContactMemory", {})
local ContactIdentity = BFL:GetModule("ContactIdentity")

local SETTINGS_DESIGNER_PAGE_ID = "privacy.notes"

local DEFAULT_SETTINGS = {
	showTooltipSection = true,
	hideInStreamerMode = true,
	nextTagId = 1,
}

local TAG_COLORS = {
	{ r = 0.36, g = 0.70, b = 1.00 },
	{ r = 0.48, g = 0.82, b = 0.42 },
	{ r = 1.00, g = 0.72, b = 0.28 },
	{ r = 0.92, g = 0.45, b = 0.58 },
	{ r = 0.72, g = 0.58, b = 1.00 },
}

local function ShallowCopyColor(color)
	if type(color) ~= "table" then
		return nil
	end
	return {
		r = color.r or 1,
		g = color.g or 1,
		b = color.b or 1,
	}
end

local function GetPopupEditBox(dialog)
	return dialog and (dialog.EditBox or dialog.editBox)
end

local function HasAnyTags(tags)
	if type(tags) ~= "table" then
		return false
	end
	return next(tags) ~= nil
end

local function RefreshSurfaces(refreshCallback)
	if type(refreshCallback) == "function" then
		refreshCallback()
	end
	if BFL and BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end
end

local function SavePrivateNote(contactKey, text, refreshCallback, uid)
	local saved, hasNewText = ContactMemory:SetPrivateNote(contactKey, text, uid)
	if not saved then return false end
	RefreshSurfaces(refreshCallback)
	if not (hasNewText and ContactMemory:IsEnabled())
		or ContactMemory:GetSetting("showTooltipSection", true) ~= false then
		return true
	end

	local hints = BFL:GetInteractionModule("FeatureHints")
	local settings = BFL:GetModule("Settings")
	if not (hints and settings) then return true end

	local L = BFL.L
	local path = L.CONTACT_MEMORY_TITLE .. " > " .. L.CONTACT_MEMORY_SETTINGS_TOOLTIPS
	if settings:IsSettingsCenterEnabled() then
		path = L.SETTINGS_CENTER_CATEGORY_PRIVACY .. " > " .. path
	end
	hints:Show({
		id = "privateNotes.tooltips",
		title = L.PRIVATE_NOTE_HINT_TITLE,
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\check-circle.blp",
		entries = {
			{
				text = L.PRIVATE_NOTE_HINT_TOOLTIPS,
				path = path,
				page = SETTINGS_DESIGNER_PAGE_ID,
				control = "contactMemory.showTooltipSection",
				category = 14,
				legacySection = "privateNotesTooltips",
			},
		},
	})
	return true
end

local function NotifySettingsChanged(refreshCallback)
	if BFL then
		BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
		local FriendsList = BFL.GetModule and BFL:GetModule("FriendsList")
		if FriendsList and FriendsList.InvalidateSettingsCache then
			FriendsList:InvalidateSettingsCache()
		end
		local PreviewMode = BFL.GetModule and BFL:GetModule("PreviewMode")
		if PreviewMode and PreviewMode.OnSettingChanged then
			PreviewMode:OnSettingChanged("contactMemory")
		end
	end
	RefreshSurfaces(refreshCallback)
end

local function SafeTime()
	return time and time() or 0
end

function ContactMemory:NormalizeDB()
	if type(BetterFriendlistDB) ~= "table" then
		return nil
	end

	if type(BetterFriendlistDB.contactMemory) ~= "table" then
		BetterFriendlistDB.contactMemory = {}
	end

	local db = BetterFriendlistDB.contactMemory
	if db.version == nil then
		local database = BFL:GetModule("DB")
		if database and database.MigratePrivateNotes then database:MigratePrivateNotes(db) end
	end
	if db.enabled == nil then
		db.enabled = false
	end
	if type(db.contacts) ~= "table" then
		db.contacts = {}
	end
	if type(db.tags) ~= "table" then
		db.tags = {}
	end
	if type(db.settings) ~= "table" then
		db.settings = {}
	end

	for key, value in pairs(DEFAULT_SETTINGS) do
		if db.settings[key] == nil then
			db.settings[key] = value
		end
	end

	return db
end

-- A successful import replaces the profile in place. Invalidate callbacks
-- from the old profile even when the new note has exactly the same text.
function ContactMemory:OnProfileChanged()
	self.profileVersion = (self.profileVersion or 0) + 1
	if self.noteDialog then self.noteDialog:Hide() end
	if StaticPopup_Hide then StaticPopup_Hide("BFL_CONTACT_MEMORY_SET_NOTE") end
end

function ContactMemory:Initialize()
	self:NormalizeDB()

	StaticPopupDialogs["BFL_CONTACT_MEMORY_SET_NOTE"] = {
		text = (BFL.L and BFL.L.CONTACT_MEMORY_NOTE_PROMPT) or "Private note for %s:",
		button1 = ACCEPT,
		button2 = CANCEL,
		hasEditBox = true,
		editBoxWidth = 260,
		OnShow = function(dialog, data)
			if not data or not self:CanUseNoteKey(data.contactKey, nil, false) or not self:CanDisplayPrivateData() then
				dialog:Hide()
				return
			end
			data.profileVersion = self.profileVersion
			local editBox = GetPopupEditBox(dialog)
			if editBox then
				editBox:SetText(data and data.note or "")
				editBox:SetFocus()
				editBox:HighlightText()
			end
		end,
		OnAccept = function(dialog, data)
			local editBox = GetPopupEditBox(dialog)
			if data and data.profileVersion == self.profileVersion and data.contactKey and editBox and self:CanDisplayPrivateData() then
				SavePrivateNote(data.contactKey, editBox:GetText(), data.refreshCallback)
			end
		end,
		EditBoxOnEnterPressed = function(editBox, data)
			local dialog = editBox:GetParent()
			local popupData = data or (dialog and dialog.data)
			if popupData and popupData.profileVersion == self.profileVersion and popupData.contactKey and self:CanDisplayPrivateData() then
				SavePrivateNote(popupData.contactKey, editBox:GetText(), popupData.refreshCallback)
			end
			if dialog then
				dialog:Hide()
			end
		end,
		EditBoxOnEscapePressed = function(editBox)
			editBox:GetParent():Hide()
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}

end

function ContactMemory:GetEnabledSetting()
	local db = self:NormalizeDB()
	return db ~= nil and db.enabled == true
end

function ContactMemory:IsEnabled()
	return self:GetEnabledSetting()
end

function ContactMemory:SetEnabled(enabled, refreshCallback)
	local db = self:NormalizeDB()
	if not db then
		return false
	end
	local newValue = enabled == true
	if db.enabled == newValue then
		return true
	end
	db.enabled = newValue
	if not newValue and self.noteDialog then self.noteDialog:Hide() end
	NotifySettingsChanged(refreshCallback)
	return true
end

function ContactMemory:GetSettings()
	local db = self:NormalizeDB()
	return db and db.settings or DEFAULT_SETTINGS
end

function ContactMemory:GetSetting(key, defaultValue)
	local settings = self:GetSettings()
	if type(settings) == "table" and settings[key] ~= nil then
		return settings[key]
	end
	if defaultValue ~= nil then
		return defaultValue
	end
	return DEFAULT_SETTINGS[key]
end

function ContactMemory:SetSetting(key, value, refreshCallback)
	if DEFAULT_SETTINGS[key] == nil then
		return false
	end
	local db = self:NormalizeDB()
	if not db then
		return false
	end
	if db.settings[key] == value then
		return true
	end
	db.settings[key] = value
	if self.noteDialog and not self:CanDisplayPrivateData() then self.noteDialog:Hide() end
	NotifySettingsChanged(refreshCallback)
	return true
end

function ContactMemory:CanDisplayPrivateData()
	if not self:IsEnabled() then
		return false
	end

	local hideInStreamerMode = self:GetSetting("hideInStreamerMode", true)
	local streamer = BFL.StreamerMode
	local active = hideInStreamerMode and streamer and streamer.IsActive and streamer:IsActive()
	return self:IsPrivateNoteVisible(hideInStreamerMode, active)
end

function ContactMemory:IsPrivateNoteVisible(hideInStreamerMode, streamerActive)
	return not (hideInStreamerMode and streamerActive)
end

function ContactMemory:NormalizePlayerName(name, realm)
	return ContactIdentity:NormalizePlayerName(name, realm)
end

function ContactMemory:GetContactKeyFromPlayerName(name, realm)
	return ContactIdentity:GetContactKeyFromPlayerName(name, realm)
end

-- Only private notes retire numeric aliases. Shared contact identities still
-- serve tags and other callers with their own lifetime rules.
local function Secret(value)
	return BFL.IsSecret and BFL:IsSecret(value)
end

local function Readable(value)
	return not Secret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
		and not (canaccesstable and not canaccesstable(value))
end

local function StableKey(key)
	if not Secret(key) and type(key) == "string" and key ~= "" and key ~= "bnet:unknown"
		and not key:match("^bnet:%d+$") then return key end
end

local function IsTitleKey(key)
	return key and key:sub(1, 2) == "t:"
end

-- Keep the session UID only in the action that opened the editor. Matching
-- the marker alone after the menu opened would let a moved marker retarget it.
function ContactMemory:CanUseNoteKey(key, uid, fresh)
	if not StableKey(key) then return false end
	if not IsTitleKey(key) then return true end
	local known = BFL:GetModule("KnownCharacters")
	local token = known and known:GetTitleMarkerForCurrentScope(key)
	local db = BFL:GetModule("DB")
	return BFL.IsForever and token and uid and db and db:GetVerifiedTitleFriendToken(uid, fresh, not fresh) == token
end

function ContactMemory:GetNoteActionUID(key)
	if StableKey(key) and IsTitleKey(key) then
		local known = BFL:GetModule("KnownCharacters")
		local token = known and known:GetTitleMarkerForCurrentScope(key)
		local db = BFL:GetModule("DB")
		if token and db then return db:FindVerifiedTitleFriendUID(token) end
	end
end

function ContactMemory:GetContactKeyFromBattleTag(battleTag)
	if Secret(battleTag) or type(battleTag) ~= "string" then return end
	return StableKey(ContactIdentity:GetContactKeyFromBattleTag(battleTag))
end

function ContactMemory:ResolveContactKeyFromFriend(friend, expectedGroupKey)
	if Readable(friend) then
		if Secret(friend.type) then return end
		if friend.type == "bnet" then
			local tag = self:GetContactKeyFromBattleTag(friend.battleTag)
			if tag then return tag end
			if not BFL.IsForever then return end
			local account, game = friend.accountInfo, friend.gameAccountInfo
			if Secret(account) or (account ~= nil and not Readable(account))
				or Secret(game) or (game ~= nil and not Readable(game)) then return end
			account = account or friend
			local uid = BFL.FriendNotes.GetTitleFriendUID(account)
			if not uid or Secret(friend.bnetAccountID)
				or (friend.bnetAccountID and friend.bnetAccountID ~= account.bnetAccountID) then return end
			-- ResolveIdentity checks this row's exact marker against the
			-- already verified roster and scopes it by project and region.
			local known = BFL:GetModule("KnownCharacters")
			local owner = known and known:ResolveIdentity(friend)
			if IsTitleKey(owner) then
				if expectedGroupKey ~= nil and expectedGroupKey ~= "bnet_title_" .. owner:match("([^:]+)$") then return end
				return owner, uid
			end
			return
		end
	elseif Secret(friend) or type(friend) ~= "string" then
		return
	end
	return StableKey(ContactIdentity:ResolveContactKeyFromFriend(friend))
end

function ContactMemory:ResolveContactKeyFromContext(contextData)
	if not Readable(contextData) then return end
	if Secret(contextData.bnetIDAccount) or contextData.bnetIDAccount ~= nil then
		return self:GetContactKeyFromBattleTag(contextData.battleTag)
	end
	return StableKey(ContactIdentity:ResolveContactKeyFromContext(contextData))
end

function ContactMemory:ResolveContactKeyFromIgnore(squelchType, index)
	local key, name = ContactIdentity:ResolveContactKeyFromIgnore(squelchType, index)
	return StableKey(key), name
end

function ContactMemory:GetContact(contactKey, create)
	if not StableKey(contactKey) then
		return nil
	end
	local PreviewMode = BFL:GetModule("PreviewMode")
	if PreviewMode and PreviewMode.GetMockContact then
		local mockContact, handled = PreviewMode:GetMockContact(contactKey)
		if handled then
			return mockContact
		end
	end
	local db = self:NormalizeDB()
	if not db then
		return nil
	end

	local contact = db.contacts[contactKey]
	if not contact and create then
		local now = SafeTime()
		contact = {
			tags = {},
			firstSeen = now,
			lastSeen = now,
			lastSeenSource = "manual",
		}
		db.contacts[contactKey] = contact
	end

	if contact then
		if type(contact.tags) ~= "table" then
			contact.tags = {}
		end
		if not contact.firstSeen then
			contact.firstSeen = SafeTime()
		end
	end

	return contact
end

function ContactMemory:UpsertContact(source, contactInfo)
	if type(contactInfo) ~= "table" then
		return nil
	end

	local key = contactInfo.key or self:ResolveContactKeyFromFriend(contactInfo)
	if not key then
		return nil
	end

	local contact = self:GetContact(key, true)
	if not contact then
		return nil
	end

	contact.lastSeen = SafeTime()
	contact.lastSeenSource = source or contact.lastSeenSource or "manual"
	contact.displayName = ContactIdentity:CleanString(contactInfo.displayName) or contact.displayName
	contact.normalizedName = ContactIdentity:CleanString(contactInfo.normalizedName) or contact.normalizedName
	contact.battleTag = ContactIdentity:CleanString(contactInfo.battleTag) or contact.battleTag

	return key, contact
end

function ContactMemory:CleanupContact(contactKey)
	local db = self:NormalizeDB()
	local contact = db and db.contacts[contactKey]
	if not contact then
		return
	end
	if not contact.privateNote and not HasAnyTags(contact.tags) then
		db.contacts[contactKey] = nil
	end
end

function ContactMemory:SetPrivateNote(contactKey, note, uid)
	if not self:CanUseNoteKey(contactKey, uid, true) then return false end
	local contact = self:GetContact(contactKey, true)
	if not contact then
		return false
	end

	note = ContactIdentity:CleanString(note)
	local hasNewText = note ~= nil and note ~= contact.privateNote
	contact.privateNote = note
	contact.lastSeen = SafeTime()
	contact.lastSeenSource = "manual"
	self:CleanupContact(contactKey)
	return true, hasNewText
end

function ContactMemory:GetSortedTags()
	local db = self:NormalizeDB()
	local sorted = {}
	if not db then
		return sorted
	end

	for tagId, tag in pairs(db.tags) do
		if type(tag) == "table" then
			sorted[#sorted + 1] = {
				id = tagId,
				name = tag.name or tagId,
				order = tag.order or 0,
				color = tag.color,
			}
		end
	end

	table.sort(sorted, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return tostring(a.name):lower() < tostring(b.name):lower()
	end)

	return sorted
end

function ContactMemory:CreateTag(name)
	local db = self:NormalizeDB()
	name = ContactIdentity:CleanString(name)
	if not db or not name then
		return nil
	end

	local baseId = name:lower():gsub("[^%w]+", "_"):gsub("^_+", ""):gsub("_+$", "")
	if baseId == "" then
		baseId = "tag"
	end

	local tagId = baseId
	local suffix = 1
	while db.tags[tagId] and db.tags[tagId].name ~= name do
		suffix = suffix + 1
		tagId = baseId .. "_" .. suffix
	end

	if not db.tags[tagId] then
		local order = db.settings.nextTagId or 1
		local color = TAG_COLORS[((order - 1) % #TAG_COLORS) + 1]
		db.tags[tagId] = {
			name = name,
			order = order,
			color = ShallowCopyColor(color),
		}
		db.settings.nextTagId = order + 1
	end

	return tagId
end

function ContactMemory:SetTag(contactKey, tagId, enabled)
	local db = self:NormalizeDB()
	if not db or not db.tags[tagId] then
		return false
	end

	local contact = self:GetContact(contactKey, enabled == true)
	if not contact then
		return false
	end

	if enabled then
		contact.tags[tagId] = true
	else
		contact.tags[tagId] = nil
	end

	contact.lastSeen = SafeTime()
	contact.lastSeenSource = "manual"
	self:CleanupContact(contactKey)
	return true
end

function ContactMemory:ClearTags(contactKey)
	local contact = self:GetContact(contactKey, false)
	if not contact then
		return
	end
	contact.tags = {}
	self:CleanupContact(contactKey)
end

function ContactMemory:GetContactTagNames(contactKey)
	local db = self:NormalizeDB()
	local contact = self:GetContact(contactKey, false)
	local names = {}
	if not db or not contact or type(contact.tags) ~= "table" then
		return names
	end

	for _, tag in ipairs(self:GetSortedTags()) do
		if contact.tags[tag.id] then
			names[#names + 1] = tag.name
		end
	end

	return names
end

local function AddUniqueKey(target, seen, key)
	if not StableKey(key) or seen[key] then
		return
	end
	seen[key] = true
	target[#target + 1] = key
end

function ContactMemory:GetRelatedContactKeysFromFriend(friend, primaryKey)
	local keys = {}
	local seen = {}
	AddUniqueKey(keys, seen, primaryKey or self:ResolveContactKeyFromFriend(friend))

	if type(friend) == "string" then
		AddUniqueKey(keys, seen, self:ResolveContactKeyFromFriend(friend))
		return keys
	end
	if not Readable(friend) or Secret(friend.type) or IsTitleKey(keys[1]) then return keys end

	local gameAccountInfo = Readable(friend.gameAccountInfo) and friend.gameAccountInfo or nil
	if friend.type == "bnet" then
		AddUniqueKey(keys, seen, self:GetContactKeyFromBattleTag(friend.battleTag))
		if not keys[1] then return keys end
		AddUniqueKey(keys, seen, self:GetContactKeyFromPlayerName(
			ContactIdentity:FirstCleanString(friend.characterName, gameAccountInfo and gameAccountInfo.characterName),
			ContactIdentity:FirstCleanString(friend.realmName, gameAccountInfo and gameAccountInfo.realmName)
		))
	else
		AddUniqueKey(keys, seen, self:GetContactKeyFromPlayerName(
			ContactIdentity:FirstCleanString(friend.name, friend.characterName),
			ContactIdentity:FirstCleanString(friend.realmName)
		))
	end

	return keys
end

function ContactMemory:FindTooltipContactKey(contactKeys)
	if type(contactKeys) ~= "table" then
		return nil
	end
	for _, contactKey in ipairs(contactKeys) do
		local contact = self:GetContact(contactKey, false)
		if contact and contact.privateNote then
			return contactKey
		end
	end
	return StableKey(contactKeys[1])
end

function ContactMemory:GetTooltipSummary(contactKey, uid)
	if not self:CanUseNoteKey(contactKey, uid, false) or not self:CanDisplayPrivateData() then
		return nil
	end

	local settings = self:GetSettings()
	if self:GetSetting("showTooltipSection", settings.showTooltipSection ~= false) == false then
		return nil
	end

	local contact = self:GetContact(contactKey, false)
	if not contact then
		return nil
	end

	local note = contact.privateNote
	if not note then
		return nil
	end

	if note and note:len() > 260 then
		local last = 257
		while last > 0 and note:byte(last + 1) >= 128 and note:byte(last + 1) < 192 do
			last = last - 1
		end
		note = note:sub(1, last) .. "..."
	end

	return {
		title = (BFL.L and BFL.L.CONTACT_MEMORY_TOOLTIP_TITLE) or "Notes & Tags",
		note = note,
	}
end

function ContactMemory:AddTooltipLines(tooltip, contactKey)
	if not tooltip or not tooltip.AddLine then
		return false
	end

	local summary = self:GetTooltipSummary(contactKey)
	if not summary then
		return false
	end

	return self:AddTooltipSummaryLines(tooltip, summary)
end

function ContactMemory:AddTooltipSummaryLines(tooltip, summary)
	if not tooltip or not tooltip.AddLine or type(summary) ~= "table" then
		return false
	end

	tooltip:AddLine(" ")
	tooltip:AddLine(summary.title, 1, 0.82, 0, true)
	if summary.tagsText then
		tooltip:AddLine(summary.tagsText, 0.50, 0.78, 1.00, true)
	end
	if summary.note then
		tooltip:AddLine(summary.note, 1, 1, 1, true)
	end
	if tooltip.Show then
		tooltip:Show()
	end
	return true
end

function ContactMemory:GetTooltipSummaryForFriend(friendData, includeFriendTags)
	if Secret(friendData) or (type(friendData) == "table" and not Readable(friendData)) then return end
	local key, uid = self:ResolveContactKeyFromFriend(friendData)
	local canDisplay = key and self:CanDisplayPrivateData()
	local tooltipKey = canDisplay and self:FindTooltipContactKey(self:GetRelatedContactKeysFromFriend(friendData, key)) or key

	local displayName
	local battleTag
	if type(friendData) == "table" then
		displayName = ContactIdentity:FirstCleanString(friendData.name, friendData.accountName, friendData.battleTag)
		battleTag = ContactIdentity:CleanString(friendData.battleTag)
	elseif type(friendData) == "string" then
		displayName = friendData:gsub("^bnet_", ""):gsub("^wow_", "")
	end

	if canDisplay then
		self:UpsertContact("friend-tooltip", {
			key = key,
			displayName = displayName,
			battleTag = battleTag,
		})
	end
	local summary = canDisplay and self:GetTooltipSummary(tooltipKey, uid) or nil
	if includeFriendTags == false then return summary, tooltipKey, key end
	local FriendTags = BFL:GetModule("FriendTags")
	local friendTagText = FriendTags and FriendTags.GetTooltipTextForFriend and FriendTags:GetTooltipTextForFriend(friendData, false)
	if friendTagText then
		if summary then
			if summary.tagsText and summary.tagsText ~= friendTagText then
				summary.tagsText = summary.tagsText .. ", " .. friendTagText
			elseif not summary.tagsText then
				summary.tagsText = friendTagText
			end
		else
			summary = {
				title = (BFL.L and BFL.L.CONTACT_MEMORY_TOOLTIP_TITLE) or "Notes & Tags",
				tagsText = friendTagText,
			}
		end
	end
	return summary, tooltipKey, key
end

function ContactMemory:AddTooltipLinesForFriend(tooltip, friendData)
	if not tooltip or not tooltip.AddLine then
		return false
	end

	local summary = self:GetTooltipSummaryForFriend(friendData)
	if not summary then
		return false
	end

	return self:AddTooltipSummaryLines(tooltip, summary)
end

function ContactMemory:AddTooltipLinesForIgnore(tooltip, squelchType, index)
	if not self:CanDisplayPrivateData() then return false end
	local key, displayName = self:ResolveContactKeyFromIgnore(squelchType, index)
	if not key then
		return false
	end
	self:UpsertContact("ignore-tooltip", { key = key, displayName = displayName })
	return self:AddTooltipLines(tooltip, key)
end

function ContactMemory:EnsureNoteDialog()
	if self.noteDialog then
		return self.noteDialog
	end

	local L = BFL.L or {}
	local frame = CreateFrame("Frame", "BFLContactMemoryNoteDialog", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(500, 340)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:SetScript("OnHide", function(owner)
		owner.contactKey, owner.refreshCallback, owner.original, owner.removing, owner.titleUID = nil, nil, nil, nil, nil
		if owner.editBox then
			owner.editBox:ClearFocus()
			owner.editBox:SetText("")
			owner.targetLabel:SetText("")
		end
	end)
	frame:Hide()

	frame.title = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlight")
	frame.title:SetPoint("TOP", 0, -6)
	frame.title:SetText(L.CONTACT_MEMORY_EDIT_NOTE or "Edit Private Note")

	frame.targetLabel = frame:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontNormal")
	frame.targetLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -36)
	frame.targetLabel:SetPoint("RIGHT", frame, "RIGHT", -18, 0)
	frame.targetLabel:SetHeight(18)
	frame.targetLabel:SetJustifyH("LEFT")

	local inputBackdrop = CreateFrame("Frame", nil, frame, "BackdropTemplate")
	inputBackdrop:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -60)
	inputBackdrop:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -34, 54)
	BFL.SetOwnedBackdrop(inputBackdrop, {
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	inputBackdrop:SetBackdropColor(0.018, 0.016, 0.012, 0.92)
	inputBackdrop:SetBackdropBorderColor(0.42, 0.31, 0.10, 0.72)

	local scrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
	scrollFrame:SetPoint("TOPLEFT", inputBackdrop, "TOPLEFT", 8, -8)
	scrollFrame:SetPoint("BOTTOMRIGHT", inputBackdrop, "BOTTOMRIGHT", -24, 8)
	frame.scrollFrame = scrollFrame

	local editBox = CreateFrame("EditBox", nil, scrollFrame)
	editBox:SetMultiLine(true)
	editBox:SetAutoFocus(false)
	editBox:SetFontObject("BetterFriendlistFontHighlightSmall")
	editBox:SetTextInsets(2, 2, 2, 2)
	editBox:SetScript("OnEscapePressed", function()
		frame:Hide()
	end)
	editBox:SetScript("OnTabPressed", function(box)
		box:Insert("    ")
	end)
	scrollFrame:SetScrollChild(editBox)
	frame.editBox = editBox

	frame:SetScript("OnSizeChanged", function(owner, width, height)
		local editWidth = math.max(260, (width or 500) - 84)
		local editHeight = math.max(160, (height or 340) - 140)
		owner.editBox:SetSize(editWidth, editHeight)
	end)
	editBox:SetSize(416, 200)

	local clearButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	clearButton:SetSize(220, 24)
	clearButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 18)
	clearButton:SetText(L.CONTACT_MEMORY_CLEAR_NOTE or "Clear Private Note")
	clearButton:SetNormalFontObject("BetterFriendlistFontNormal")
	clearButton:SetHighlightFontObject("BetterFriendlistFontHighlight")
	frame.clearButton = clearButton
	function frame:MarkRemoval(remove)
		self.removing = remove
		self.scrollFrame:SetShown(not remove)
		self.removalHint:SetShown(remove)
		self.clearButton:SetText(remove and L.FRIEND_TIME_UNDO_REMOVE or L.CONTACT_MEMORY_CLEAR_NOTE)
		self.saveButton:SetText(remove and L.FILTER_BUILDER_DELETE or SAVE or ACCEPT)
		if remove then self.editBox:ClearFocus() else self.editBox:SetFocus() end
	end
	frame.removalHint = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
	frame.removalHint:SetPoint("LEFT", inputBackdrop, "LEFT", 20, 0)
	frame.removalHint:SetPoint("RIGHT", inputBackdrop, "RIGHT", -20, 0)
	frame.removalHint:SetText(L.CONTACT_REMOVE_PENDING)
	clearButton:SetScript("OnClick", function()
		frame:MarkRemoval(not frame.removing)
	end)

	local cancelButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	cancelButton:SetSize(96, 24)
	cancelButton:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 18)
	cancelButton:SetText(CANCEL or "Cancel")
	cancelButton:SetNormalFontObject("BetterFriendlistFontNormal")
	cancelButton:SetHighlightFontObject("BetterFriendlistFontHighlight")
	cancelButton:SetScript("OnClick", function()
		frame:Hide()
	end)

	local saveButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	saveButton:SetSize(96, 24)
	saveButton:SetPoint("RIGHT", cancelButton, "LEFT", -8, 0)
	saveButton:SetText(SAVE or ACCEPT or "Save")
	saveButton:SetNormalFontObject("BetterFriendlistFontNormal")
	saveButton:SetHighlightFontObject("BetterFriendlistFontHighlight")
	frame.saveButton = saveButton
	saveButton:SetScript("OnClick", function()
		if not frame.contactKey or not ContactMemory:CanDisplayPrivateData() then frame:Hide(); return end
		local live = ContactMemory:GetContact(frame.contactKey, false)
		if (live and live.privateNote or "") ~= frame.original then
			frame.targetLabel:SetText(L.CONTACT_NOTE_CHANGED)
			return
		end
		local saved = SavePrivateNote(frame.contactKey, frame.removing and "" or frame.editBox:GetText(), frame.refreshCallback, frame.titleUID)
		if not saved then
			frame.targetLabel:SetText(L.CONTACT_NOTE_CHANGED)
			return
		end
		frame:Hide()
	end)

	self.noteDialog = frame
	return frame
end

function ContactMemory:ShowNoteDialog(contactKey, displayName, refreshCallback, remove, uid)
	if not self:CanDisplayPrivateData() or not self:CanUseNoteKey(contactKey, uid, true) then return end
	local contact = self:GetContact(contactKey, false)
	local dialog = self:EnsureNoteDialog()
	if dialog:IsShown() and (dialog.removing or dialog.editBox:GetText() ~= dialog.original) then
		dialog:Raise()
		if dialog.contactKey ~= contactKey and UIErrorsFrame then UIErrorsFrame:AddMessage(BFL.L.CONTACT_FINISH_EDIT, 1, 0.7, 0.2) end
		return dialog
	end
	if type(displayName) == "function" then displayName = displayName() end
	if BFL:IsSecret(displayName) or type(displayName) ~= "string" or displayName == "" then displayName = BFL.L.UNKNOWN end
	local prompt = (BFL.L and BFL.L.CONTACT_MEMORY_NOTE_PROMPT) or "Private note for %s:"
	dialog.contactKey, dialog.titleUID = contactKey, uid
	dialog.refreshCallback = refreshCallback
	dialog.title:SetText((BFL.L and BFL.L.CONTACT_MEMORY_EDIT_NOTE) or "Edit Private Note")
	dialog.targetLabel:SetText(string.format(prompt, displayName))
	dialog.original = contact and contact.privateNote or ""
	dialog.editBox:SetText(dialog.original)
	dialog.clearButton:SetEnabled(dialog.original ~= "")
	dialog.editBox:SetCursorPosition(dialog.editBox:GetNumLetters())
	dialog:Show()
	dialog:Raise()
	dialog:MarkRemoval(remove == true and dialog.original ~= "")
	return dialog
end

function ContactMemory:GetMenuItems(contactKey, displayName, refreshCallback, includeTitle)
	local uid = self:GetNoteActionUID(contactKey)
	if not self:CanDisplayPrivateData() or not self:CanUseNoteKey(contactKey, uid, false) then
		return {}
	end

	local L = BFL.L or {}
	local contact = self:GetContact(contactKey, false)
	local items = {}
	local version = self.profileVersion

	if includeTitle then
		items[#items + 1] = {
			type = "title",
			text = L.CONTACT_MEMORY_TITLE or "Private Notes",
		}
	end

	items[#items + 1] = {
		text = L.CONTACT_MEMORY_EDIT_NOTE or "Edit Private Note",
		func = function()
			if self.profileVersion == version then self:ShowNoteDialog(contactKey, displayName, refreshCallback, false, uid) end
		end,
	}

	if contact and contact.privateNote then
		items[#items + 1] = {
			text = L.CONTACT_MEMORY_CLEAR_NOTE or "Clear Private Note",
			func = function()
				if self.profileVersion == version then self:ShowNoteDialog(contactKey, displayName, refreshCallback, true, uid) end
			end,
		}
	end

	return items
end

function ContactMemory:PopulateMenu(rootDescription, contactKey, displayName, refreshCallback)
	local uid = self:GetNoteActionUID(contactKey)
	if not rootDescription or not rootDescription.CreateButton or not self:CanDisplayPrivateData()
		or not self:CanUseNoteKey(contactKey, uid, false) then
		return false
	end
	-- The friend menu already recorded the contact. Its dialog label can be masked.
	local L = BFL.L or {}
	local contact = self:GetContact(contactKey, false)
	local version = self.profileVersion
	rootDescription:CreateButton(L.CONTACT_MEMORY_EDIT_NOTE or "Edit Private Note", function()
		if self.profileVersion ~= version then return end
		local label = displayName
		if type(label) == "function" then label = label() or L.UNKNOWN end
		self:ShowNoteDialog(contactKey, label, refreshCallback, false, uid)
	end)

	if contact and contact.privateNote then
		rootDescription:CreateButton(L.CONTACT_MEMORY_CLEAR_NOTE or "Clear Private Note", function()
			if self.profileVersion == version then self:ShowNoteDialog(contactKey, displayName, refreshCallback, true, uid) end
		end)
	end

	return true
end

function ContactMemory:OpenMenu(anchor, contactKey, displayName, refreshCallback)
	if not self:IsEnabled() or not StableKey(contactKey) then
		return false
	end

	self:UpsertContact("context-menu", { key = contactKey, displayName = displayName })

	if not BFL.OpenSimpleContextMenu then
		return false
	end

	local version = self.profileVersion
	return BFL.OpenSimpleContextMenu(anchor or UIParent, "BFLContactMemoryDropdown", function()
		if self.profileVersion ~= version then return {} end
		return self:GetMenuItems(contactKey, displayName, refreshCallback, true)
	end)
end

return ContactMemory
