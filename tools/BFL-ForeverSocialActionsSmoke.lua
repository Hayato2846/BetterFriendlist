-- Lua 5.4: lua tools/BFL-ForeverSocialActionsSmoke.lua <repo> <Forever UI source> <Classic UI source>
-- Exercises production copy/remove menus and native Add Friend delegation.
-- Mocks cannot verify Blizzard's secure execution or a live server lookup.
local repo = assert(arg[1], "repository root is required")
local AddOns = dofile(repo .. "/tools/BFL-SmokeAddOns.lua")
local forever = AddOns(assert(arg[2], "Forever UI source root is required"))
local classic = AddOns(assert(arg[3], "Classic UI source root is required"))
local function read(root, path)
	local file = assert(io.open(root .. "/" .. path, "rb"))
	local content = file:read("*a")
	file:close()
	return content
end
local function between(source, first, last)
	local start = assert(source:find(first, 1, true), "missing anchor: " .. first)
	local finish = assert(source:find(last, start + #first, true), "missing anchor: " .. last)
	return source:sub(start, finish - 1)
end
local BFL = { L = {}, modules = {}, IsRetail = true }
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
function BFL:GetInteractionModule(name) return self:GetModule(name) end
function BFL:GetModule(name) return self.modules[name] end
function BFL:RegisterLocale() end
local secret = setmetatable({}, { __tostring = function() error("secret inspected") end })
function BFL:IsSecret(value) return rawequal(value, secret) end
local env = setmetatable({ BFL = BFL, L = BFL.L, BFL_LOCALE_ENUS = BFL.L, SlashCmdList = {},
	StaticPopupDialogs = {}, FULL_PLAYER_NAME = "%s-%s", SEND_REQUEST = "Send Request", CANCEL = "Cancel",
	CLOSE = "Close", ACCEPT = "Accept", COPY_CHARACTER_NAME = "Copy Character Name",
	REMOVE_TITLE_FRIEND_CONFIRMATION = "WoW friend: %s", BATTLETAG_REMOVE_FRIEND_CONFIRMATION = "BattleTag friend: %s",
	REMOVE_FRIEND_CONFIRMATION = "Real ID friend: %s", ERR_SYSTEM_DISABLED = "Disabled", BATTLENET_UNAVAILABLE = "Disconnected",
	Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = "-" } },
	Enum = { BattleNetFriendLevel = { BattleTag = 1, RealID = 2, Title = 3 } },
}, { __index = _G })
local function execute(content, label)
	return assert(load(content, "@" .. label, "t", env))("BetterFriendlist", BFL)
end
execute(read(repo, "Locales/enUS.lua"), "Locales/enUS.lua")
execute(read(repo, "Utils/ClassicCompat.lua"), "Utils/ClassicCompat.lua")
execute(read(repo, "Utils/FriendNotes.lua"), "Utils/FriendNotes.lua")
execute(read(repo, "Utils/FriendActions.lua"), "Utils/FriendActions.lua")
execute(read(repo, "BetterFriendlist_Interactions/Modules/Dialogs.lua"), "BetterFriendlist_Interactions/Modules/Dialogs.lua")
execute(read(forever, "Blizzard_FrameXMLUtil/Camelot/NameUtil.lua"), "Blizzard Camelot NameUtil")
local assertions = 0
local function check(value, message) assertions = assertions + 1; assert(value, message) end
local function equal(actual, expected, message)
	check(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local regional, connected, titleEnabled, realIDEnabled = true, true, true, true
env.RegionalUniqueNamesEnabled = function() return regional end
env.BNFeaturesEnabledAndConnected = function() return connected end
env.BNGetInfo = function() return nil, "MyTag#1234", nil, nil, nil, nil, true end
env.C_AddOns = { IsAddOnLoaded = function() return true end }
local sentTitles, sentAccounts, addedLegacy, errors = {}, {}, {}, {}
env.C_BattleNet = {
	AreTitleFriendsEnabled = function() return titleEnabled end,
	AreRealIDFriendsEnabled = function() return realIDEnabled end,
	GetFriendLevelFromInviteText = function(text)
		return text:find("@", 1, true) and env.Enum.BattleNetFriendLevel.RealID or env.Enum.BattleNetFriendLevel.Title
	end,
	SendTitleFriendInviteByName = function(name) sentTitles[#sentTitles + 1] = name end,
}
env.BNSendFriendInvite = function(name) sentAccounts[#sentAccounts + 1] = name end
env.C_FriendList = { IsLegacyFriendSystemEnabled = function() return not titleEnabled end,
	AddFriend = function(name) addedLegacy[#addedLegacy + 1] = name end }
env.UIErrorsFrame = { AddExternalErrorMessage = function(_, message) errors[#errors + 1] = message end }

equal(BFL.GetCopyCharacterName("Ada-Lovelace", "Realm"), "Ada-Lovelace", "Forever copy omits the realm")
equal(BFL.GetCopyCharacterName("Ada", "Realm", "Lovelace"), "Ada-Lovelace", "Separate context surnames are kept")
equal(BFL.GetCopyCharacterName(secret, "Realm"), nil, "Secret copy names are rejected")
local originalNameUtil = env.NameUtil
env.NameUtil = nil
equal(BFL.GetCopyCharacterName("Ada", "Realm", "Lovelace"), "Ada-Lovelace", "Copy fallback does not drop the surname")
env.NameUtil = originalNameUtil
regional = false
equal(BFL.GetCopyCharacterName("Ada", "Realm"), "Ada-Realm", "Retail/Classic copy keeps realm information")
equal(BFL.GetCopyCharacterName("Ada-Realm", "Realm"), "Ada-Realm", "A full traditional name is not duplicated")
equal(BFL.GetCopyCharacterName("Ada", nil), "Ada", "Missing realms have no dangling separator")
regional = true

equal(BFL.GetBNetRemoveFriendPrompt({ friendLevel = 3, isBattleTagFriend = false }, "Alias"), "WoW friend: Alias", "Title wording overrides legacy flags")
equal(BFL.GetBNetRemoveFriendPrompt({ friendLevel = 1 }, "Alias"), "BattleTag friend: Alias", "BattleTag wording follows the friend level")
equal(BFL.GetBNetRemoveFriendPrompt({ friendLevel = 2 }, "Alias"), "Real ID friend: Alias", "Real ID wording is kept for actual Real ID friends")
equal(BFL.GetBNetRemoveFriendPrompt({}, "Alias"), "Remove Alias from your friends list?", "Unknown type uses neutral localized wording")
equal(BFL.GetBNetRemoveFriendPrompt({ isBattleTagFriend = false }, "Alias"), "Remove Alias from your friends list?", "Incomplete modern metadata does not guess Real ID")
equal(BFL.GetBNetRemoveFriendPrompt({ friendLevel = secret }, "Alias"), "Remove Alias from your friends list?", "Secret levels use neutral wording")
equal(BFL.GetBNetRemoveFriendPrompt(nil, secret), nil, "Secret display names are rejected")
local modernEnum = env.Enum
env.Enum = nil
equal(BFL.GetBNetRemoveFriendPrompt({ isBattleTagFriend = true }, "Alias"), "BattleTag friend: Alias", "Legacy BattleTag metadata remains supported")
equal(BFL.GetBNetRemoveFriendPrompt({ isBattleTagFriend = false }, "Alias"), "Real ID friend: Alias", "Legacy Real ID metadata remains supported")
env.Enum = modernEnum

-- Run Blizzard's actual opening, initialization, text and accept handlers.
-- Only widgets and C APIs are mocked; server lookup remains an in-game test.
execute(read(forever, "Blizzard_AddFriend/AddFriendTemplates.lua"), "Blizzard Add Friend")
local function widget()
	local value = { visible = false }
	function value:SetText(text) self.text = text end
	function value:GetText() return self.text or "" end
	function value:SetAlpha() end
	function value:SetVertexColor() end
	function value:SetTextColor() end
	function value:Show() self.visible = true end
	function value:Hide() self.visible = false end
	function value:SetFocus() self.focused = true end
	function value:Enable() self.enabled = true end
	function value:Disable() self.enabled = false end
	function value:IsEnabled() return self.enabled end
	function value:SetEnabled(enabled) self.enabled = enabled end
	function value:SetShown(shown) self.visible = shown end
	return value
end
local function option()
	return { Title = widget(), Description = widget(), IconHolder = { SecondaryIcon = widget(), FriendIcon = widget() } }
end
env.AddFriendFrame = setmetatable(widget(), { __index = env.AddFriendFrameMixin })
function env.AddFriendFrame:Layout() end
env.AddFriendEntryFrame = widget()
env.AddFriendEntryFrame.OptionsContainer = { LeftTextContainer = option(), RightTextContainer = option(), OrLabel = widget() }
env.AddFriendInfoFrame = widget()
env.AddFriendInfoFrame.InfoContainer = { LeftTextContainer = option(), RightTextContainer = option() }
env.AddFriendFrame.InfoFrame = env.AddFriendInfoFrame
env.AddFriendFrame.EntryFrame = { EditBoxContainer = { ErrorMessage = widget() } }
env.AddFriendNameEditBox, env.AddFriendNameEditBoxFill, env.AddFriendEntryFrameAcceptButton = widget(), widget(), widget()
function env.AddFriendNameEditBox:SetText(text)
	self.text = text
	env.AddFriendNameEditBox_OnTextChanged(self, false)
end
env.AutoCompleteEditBox_OnTextChanged = function() return false end
env.AutoCompleteEditBox_OnEnterPressed = function() return false end
env.C_Glue, env.InGlue = { IsOnGlueScreen = function() return false end }, function() return false end
env.InputUtil = { IsGamepadUIEnabled = function() return false end }
local targetName, infoShown = nil, true
env.GetUnitName = function() return targetName end
env.UnitIsHumanPlayer, env.UnitIsPlayer = function() return targetName ~= nil end, function() return targetName ~= nil end
env.UnitCanCooperate = function() return true end
env.C_FriendList.GetFriendInfo = function() end
env.GetCVarBool = function() return infoShown end
env.SOUNDKIT, env.PlaySound = { U_CHAT_SCROLL_BUTTON = 1, IG_MAINMENU_OPEN = 2 }, function() end
local nativeOpens, shownPopup, popupArgs = 0, nil, nil
local dialog = { EditBox = widget() }
env.StaticPopup_Show = function(id, ...) shownPopup, popupArgs = id, { ... }; return dialog end
env.StaticPopupSpecial_Show = function(frame)
	nativeOpens = nativeOpens + 1
	frame:Show()
	if frame.OnShow then frame:OnShow() end
end
env.StaticPopupSpecial_Hide = function(frame) frame:Hide() end
local nativeShow, nativeAccept = env.AddFriendFrame_Show, env.AddFriendFrame_Accept
check(env.StaticPopupDialogs.BFL_ADD_FRIEND == nil, "No BFL-owned Add Friend popup is registered")
check(BFL.SendFriendRequestByName == nil and BFL.NormalizeFriendInviteName == nil, "No custom typed-input rewriting or submission remains")
check(BFL.ShowAddFriendDialog(), "Forever delegates to Blizzard's opener")
equal(nativeOpens, 1, "Blizzard's actual frame opens once")
check(env.AddFriendEntryFrame.visible and env.AddFriendFrame.BNconnected, "Blizzard initializes the entry frame and connection state")
check(env.AddFriendNameEditBox.focused and not env.AddFriendEntryFrameAcceptButton:IsEnabled(), "Native input is focused and empty submission is disabled")
env.AddFriendNameEditBox:SetText("Ada Lovelace")
check(env.AddFriendEntryFrameAcceptButton:IsEnabled(), "Native typing enables submission")
equal(#sentTitles, 0, "Typing does not send a request")
env.AddFriendFrame_Accept()
equal(sentTitles[1], "Ada Lovelace", "Native Title submission preserves First Last, including the space")
check(not env.AddFriendFrame.visible, "Native acceptance closes the native input")
for _, name in ipairs({ "Ada-Lovelace", "Tag#1234", "ada@example.com" }) do
	BFL.ShowAddFriendDialog()
	env.AddFriendNameEditBox:SetText(name)
	env.AddFriendFrame_Accept()
end
equal(sentTitles[2], "Ada-Lovelace", "Native canonical character spelling is not rewritten")
equal(sentAccounts[1], "Tag#1234", "Native BattleTag handling is preserved")
equal(sentAccounts[2], "ada@example.com", "Native email handling is preserved")
realIDEnabled = false
BFL.ShowAddFriendDialog()
env.AddFriendNameEditBox:SetText("ada@example.com")
check(not env.AddFriendEntryFrameAcceptButton:IsEnabled(), "The native dialog disables Real ID input when unavailable")
check(env.AddFriendFrame.EntryFrame.EditBoxContainer.ErrorMessage.visible, "The native dialog shows its Real ID restriction")
env.AddFriendNameEditBox:SetText("Tag#1234")
check(env.AddFriendEntryFrameAcceptButton:IsEnabled(), "BattleTag input remains usable without Real ID")
check(not env.AddFriendFrame.EntryFrame.EditBoxContainer.ErrorMessage.visible, "The native restriction clears for allowed input")
realIDEnabled = true
equal(env.AddFriendFrame_Show, nativeShow, "BFL does not replace Blizzard's opener")
equal(env.AddFriendFrame_Accept, nativeAccept, "BFL does not hook or replace Blizzard's submit handler")
local nameXML = read(forever, "Blizzard_AddFriend/AddFriendTemplates.xml")
local nativeEnter = between(nameXML, "<OnEnterPressed>", "</OnEnterPressed>"):sub(#"<OnEnterPressed>" + 1)
local function enter() assert(load("return function(self) " .. nativeEnter .. " end", "@Blizzard Add Friend Enter", "t", env))()(env.AddFriendNameEditBox) end
BFL.ShowAddFriendDialog()
enter()
equal(#sentTitles, 2, "Native Enter on empty input sends nothing")
env.AddFriendNameEditBox:SetText("Grace Hopper")
enter()
equal(sentTitles[3], "Grace Hopper", "Native Enter preserves the space spelling too")
infoShown = false
BFL.ShowAddFriendDialog()
check(env.AddFriendInfoFrame.visible and not env.AddFriendEntryFrame.visible, "Blizzard's first-use information page is retained")
env.AddFriendFrame:ShowEntry()
check(env.AddFriendEntryFrame.visible, "Blizzard switches from information to entry normally")
infoShown, connected = true, false
BFL.ShowAddFriendDialog()
equal(errors[#errors], "Disconnected", "Disconnected Forever accounts receive Blizzard's error")
connected = true

-- Load-on-demand still opens Blizzard's frame, never a BFL substitute.
env.AddFriendFrame_Show = nil
local loaded, loadedName = false, nil
env.C_AddOns = { IsAddOnLoaded = function() return loaded end, LoadAddOn = function(name)
	loadedName, loaded, env.AddFriendFrame_Show = name, true, nativeShow
end }
check(BFL.ShowAddFriendDialog(), "The native addon can load on demand")
equal(loadedName, "Blizzard_AddFriend", "The correct Mainline addon is loaded")
env.AddFriendFrame_Show, loaded = nil, false
env.C_AddOns.LoadAddOn = function() end
check(not BFL.ShowAddFriendDialog(), "Missing native Forever UI does not fall back to a legacy friend request")
env.AddFriendFrame_Show = nativeShow
env.C_AddOns = { IsAddOnLoaded = function() return true end }

-- Classic exposes a different native opener; use its real callback and accept.
local classicFriends = read(classic, "Blizzard_UIPanels_Game/Classic/FriendsFrame.lua")
execute(between(classicFriends, "function FriendsFrameAddFriendButton_OnClick(self)", "function FriendsFrameSendMessageButton_OnClick(self)"), "Blizzard Classic opener")
execute(between(classicFriends, "function AddFriendFrame_Accept()", "function AddFriendFrame_IsValidBattlenetName("), "Blizzard Classic accept")
env.AddFriendNoteEditBox = widget()
env.AddFriendEntryFrame_Collapse = function(clear) if clear then env.AddFriendNameEditBox:SetText("") end end
env.AddFriendFrame_ShowEntry = function() env.AddFriendFrame.BNconnected = connected end
env.AddFriendFrame_ShowInfo = function() end
BFL.IsRetail, regional, titleEnabled, env.AddFriendFrame_Show = false, false, false, nil
local before = nativeOpens
check(BFL.ShowAddFriendDialog(), "Classic delegates to its native button callback")
equal(nativeOpens, before + 1, "Classic keeps the advanced native dialog")
env.AddFriendNameEditBox:SetText("Ada-Realm")
env.AddFriendFrame_Accept()
equal(addedLegacy[1], "Ada-Realm", "Native Classic accept keeps the realm-qualified identity")
targetName = "Grace-Realm"
BFL.ShowAddFriendDialog()
equal(addedLegacy[2], "Grace-Realm", "Classic retains Blizzard's direct target-add behavior")
targetName, env.FriendsFrameAddFriendButton_OnClick = nil, nil
check(BFL.ShowAddFriendDialog(), "A legacy client without either opener uses Blizzard's popup")
equal(shownPopup, "ADD_FRIEND", "Only Blizzard's legacy popup is used as fallback")
BFL.IsRetail, regional, titleEnabled = true, true, true
env.AddFriendFrame_Show, env.AddFriendFrame_Accept = nativeShow, nativeAccept

-- Unit/menu requests still retain their separate Blizzard confirmation path.
env.GenerateClosure = function(callback, ...)
	local arguments = { ... }
	return function() return callback(table.unpack(arguments)) end
end
do
	local frame = setmetatable(widget(), { __index = env.BattleNetInviteFrameMixin })
	frame.InviteeName, frame.InviteText = widget(), widget()
	function frame:IsShown() return self.visible end
	local sentIDs = {}
	env.BNSendFriendInviteByID = function(id) sentIDs[#sentIDs + 1] = id end
	env.BNet_GetAccountNameForDisplay = function(name) return name end
	env.TITLE_FRIEND_REQUEST, env.BATTLE_TAG_REQUEST = "Title", "BattleTag"
	local registry = { TriggerEvent = function(_, event, ...)
		if event == "BattleNetInviteFrame.TitleFriendInviteByNameRequested" then
			frame:OnTitleFriendInviteByNameRequested(...)
		elseif event == "BattleNetInviteFrame.BattleTagFriendInviteByIDRequested" then
			frame:OnBattleTagFriendInviteByIDRequested(...)
		end
	end }
	env.BattleNetInviteFrame, env.EventRegistry = frame, registry
	local function title() return BFL.SendTitleFriendInviteByName("Ada-Lovelace") end
	local function upgrade() return BFL.SendBattleTagFriendInviteByID("42", "Alias") end
	local function blocked(reason)
		local titles, ids, characters = #sentTitles, #sentIDs, #addedLegacy
		equal(title(), false, reason .. " blocks Title")
		equal(upgrade(), false, reason .. " blocks BattleTag")
		check(#sentTitles == titles and #sentIDs == ids and #addedLegacy == characters, reason .. " never sends")
	end
	local loaded = env.C_AddOns
	for _, build in ipairs({ 16001, 16002, 120107, 120200 }) do
		BFL.TOCVersion, BFL.IsForever = build, build < 100000
		env.C_AddOns = { IsAddOnLoaded = function() return false end, LoadAddOn = function() error("Unavailable") end }
		blocked("Blizzard_AddFriend failed to load")
		env.C_AddOns = loaded
		env.BattleNetInviteFrame = nil
		blocked("Missing confirmation frame")
		env.BattleNetInviteFrame = frame
		env.EventRegistry = nil
		blocked("Missing registry")
		env.EventRegistry = { TriggerEvent = function() error("Unavailable") end }
		blocked("Failed dispatch")
		env.EventRegistry = { TriggerEvent = function() end }
		blocked("No registered listener")
		env.EventRegistry = registry
		frame.visible = secret
		blocked("Unreadable confirmation visibility")
		frame.visible = false
		frame.OnTitleFriendInviteByNameRequested, frame.OnBattleTagFriendInviteByIDRequested = false, false
		blocked("Missing handlers")
		frame.OnTitleFriendInviteByNameRequested, frame.OnBattleTagFriendInviteByIDRequested = nil, nil
		check(not BFL.SendTitleFriendInviteByName(secret) and not BFL.SendBattleTagFriendInviteByID(secret, "Alias")
			and not BFL.SendBattleTagFriendInviteByID(42, secret), "Secret identities never reach the confirmation")
		check(not BFL.SendBattleTagFriendInviteByID(0, "Alias") and not BFL.SendBattleTagFriendInviteByID(42, ""),
			"Invalid identity or an empty confirmation label stops the upgrade")
		before = #sentTitles
		check(title(), "Context requests retain their native confirmation")
		blocked("Another confirmation is pending")
		equal(frame.InviteeName.text, "Ada-Lovelace", "Context identity is passed unchanged")
		equal(frame.InviteText.text, "Title", "Context confirmation requests Title friendship")
		equal(#sentTitles, before, "Opening sends no request")
		frame.sendInviteCallback()
		frame:Hide()
		frame:OnHide()
		equal(#sentTitles, before + 1, "Confirming sends one context request")
		equal(sentTitles[#sentTitles], "Ada-Lovelace", "Context request keeps its canonical identity")
		before = #sentIDs
		check(upgrade(), "Title upgrade opens Blizzard's separate BattleTag confirmation")
		equal(frame.InviteeName.text, "Alias", "Upgrade preserves the target label")
		equal(frame.InviteText.text, "BattleTag", "Upgrade requests BattleTag friendship")
		frame:Hide()
		frame:OnHide()
		equal(#sentIDs, before, "Cancel sends no upgrade")
		check(upgrade(), "Confirmation works again after cancellation")
		frame.sendInviteCallback()
		frame:Hide()
		frame:OnHide()
		equal(#sentIDs, before + 1, "Confirming sends exactly one BattleTag request")
		equal(sentIDs[#sentIDs], 42, "Confirmation retains the numeric account ID")
	end
	env.BattleNetInviteFrame = nil
	BFL.TOCVersion = 120007
	before = #sentTitles
	check(title() and #sentTitles == before + 1, "Older Retail retains its direct Title API")
	BFL.IsRetail, BFL.TOCVersion, titleEnabled = false, 50504, false
	before = #sentIDs
	check(upgrade() and #sentIDs == before + 1, "Classic retains its direct BattleTag API")
	check(title() and addedLegacy[#addedLegacy] == "Ada-Lovelace", "Classic retains its character friend API")
	BFL.IsRetail, BFL.IsForever, BFL.TOCVersion, titleEnabled = true, nil, nil, true
	env.BattleNetInviteFrame = frame
end

-- Global Friend Sync uses the complete Forever name for saved and live entries.
BFL.Modules = BFL.modules
execute(read(repo, "Modules/GlobalSync.lua"), "Global Friend Sync")
local sync = BFL:GetModule("GlobalSync")
local rows, tick, delayed = {}, nil, nil
local clock, locked, failedAdd = 100, false, false
env.time = function() return clock end
env.GetNormalizedRealmName = function() return "MyRealm" end
env.UnitName = function() return "Ada", "Lovelace" end
env.UnitFactionGroup = function() return "Alliance" end
env.C_ChatInfo = { InChatMessagingLockdown = function() return locked end }
env.C_Timer = {
	NewTimer = function(_, callback) delayed = callback; return {} end,
	NewTicker = function(_, callback)
		tick = function() callback({ Cancel = function() end }) end
		return {}
	end,
}
env.C_FriendList.GetNumFriends = function() return #rows end
env.C_FriendList.GetFriendInfoByIndex = function(index) return rows[index] end
env.C_FriendList.AddFriend = function(name)
	if failedAdd then error("blocked") end
	addedLegacy[#addedLegacy + 1] = name
end
env.BetterFriendlistDB = {
	enableGlobalSync = true,
	enableGlobalSyncDeletion = true,
	GlobalFriends = { Alliance = {} },
}
sync.attemptedAdds = {}
local stored = env.BetterFriendlistDB.GlobalFriends.Alliance
regional, titleEnabled = true, false
check(not sync:ShouldAddFriend("Ada-Lovelace"), "Forever rejects the current character including surname")
check(sync:ShouldAddFriend("Ada-Byron"), "A different surname is a different character")
rows = { { name = "Grace-Hopper", notes = secret, guid = secret } }
sync:ExportFriends("Alliance", "MyRealm")
equal(stored["Grace-Hopper"].notes, nil, "A secret note stays out of the database")
equal(stored["Grace-Hopper"].guid, nil, "A secret GUID stays out of the database")
equal(select(2, sync:GetFriendNameAndRealm("Grace-Hopper")), nil, "The surname is not a realm")
rows = { secret }
sync:ImportFriends("Alliance", "MyRealm")
equal(tick, nil, "A restricted roster cannot be treated as an empty list")
rows = {}
sync:ImportFriends("Alliance", "MyRealm")
locked = true
tick()
equal(sync.attemptedAdds["Grace-Hopper"], nil, "A queue paused by lockdown does not consume the attempt")
locked, failedAdd = false, true
sync:ImportFriends("Alliance", "MyRealm")
tick()
equal(sync.attemptedAdds["Grace-Hopper"], nil, "A blocked native call does not consume the attempt")
failedAdd = false
sync:ImportFriends("Alliance", "MyRealm")
tick()
equal(addedLegacy[#addedLegacy], "Grace-Hopper", "Retry sends the full Forever name unchanged")
rows = { { name = "Grace-Hopper" }, { name = "Ada-Byron" } }
sync:ExportFriends("Alliance", "MyRealm")
sync:ReconcileIndexRemoval("MyRealm")
local hooks = {}
env.hooksecurefunc = function(_, key, callback) hooks[key] = callback end
env.C_FriendList.RemoveFriendByIndex = function() end
local nativeRemoveByIndex = env.C_FriendList.RemoveFriendByIndex
sync:HookDeletionAPIs()
equal(env.C_FriendList.RemoveFriendByIndex, nativeRemoveByIndex, "Global Sync leaves Blizzard's removal function in place")
hooks.RemoveFriendByIndex(2)
rows = { secret }
sync:ReconcileIndexRemoval("MyRealm")
check(not stored["Ada-Byron"].deleted, "A protected snapshot cannot confirm an index removal")
rows = { { name = "Grace-Hopper" } }
sync:ReconcileIndexRemoval("MyRealm")
check(stored["Ada-Byron"].deleted and not stored["Grace-Hopper"].deleted, "Only the missing full name is marked as deleted")

titleEnabled = true
env.BetterFriendlistDB, env.C_ChatInfo, env.C_Timer = nil, nil, nil

-- Run the production request event callbacks through Blizzard's actual toast handler.
local requestCallbacks = execute(between(read(repo, "Modules/FriendsList.lua"),
	"local EventCallback_BNetInviteListInitialized,", "local function EventCallback_BNetInviteRemoved(")
	.. "\nreturn { added = EventCallback_BNetInviteAdded, initialized = EventCallback_BNetInviteListInitialized }",
	"friend request callbacks")
local toastCVars = { showToastWindow = "1", showToastFriendRequest = "1" }
local originalGetCVar, originalGetCVarBool = env.GetCVar, env.GetCVarBool
local originalGameRule, originalFriendsList = BFL.IsGameRuleActive, BFL.FriendsList
env.GetCVar = function(name) return toastCVars[name] end
env.GetCVarBool = function(name) return toastCVars[name] == "1" end
BFL.IsGameRuleActive = function() return false end
BFL.FriendsList = { ScheduleRefresh = function() end }
for _, native in ipairs({ { forever, "Mainline" }, { classic, "Classic" } }) do
	execute(read(native[1], "Blizzard_BNet/" .. native[2] .. "/BNet.lua"), "Blizzard BNet")
	local registered, notifications = false, {}
	env.BNToastFrame = setmetatable({
		IsEventRegistered = function() return registered end,
		AddToast = function(_, kind, count) notifications[#notifications + 1] = { kind, count } end,
	}, { __index = env.BNToastMixin })
	requestCallbacks.added(secret)
	requestCallbacks.initialized(2)
	equal(notifications[1][1], 5, native[2] .. " uses Blizzard's new request toast")
	equal(notifications[2][1], 4, native[2] .. " uses Blizzard's pending request toast")
	equal(notifications[2][2], 2, native[2] .. " preserves the pending count")
	requestCallbacks.initialized(0)
	requestCallbacks.initialized(secret)
	registered = true
	requestCallbacks.added()
	registered, toastCVars.showToastWindow = false, "0"
	requestCallbacks.added()
	toastCVars.showToastWindow, toastCVars.showToastFriendRequest = "1", "0"
	requestCallbacks.added()
	toastCVars.showToastFriendRequest = "1"
	equal(#notifications, 2, native[2] .. " suppresses empty, secret, duplicate and disabled notifications")
end
env.BNToastFrame, env.GetCVar, env.GetCVarBool = nil, originalGetCVar, originalGetCVarBool
BFL.IsGameRuleActive, BFL.FriendsList = originalGameRule, originalFriendsList

-- Exercise the production copy handler for focused accounts and plain contexts.
local legacy = read(repo, "BetterFriendlist_Interactions/Modules/NativeMenuActions.lua")
local buildCopy, replaceCopy = execute(between(legacy, "local function ShowCharacterCopy(", "\nlocal function BFL_GetDisplayedInviteTypeSafe(")
	.. "\nreturn BFL_BuildCopyNameHandler, BFL_ReplaceCopyNameButton", "copy menu handlers")
local account = { gameAccountInfo = { characterName = "Ada-Lovelace", realmName = "Realm" }, battleTag = "Tag#1234" }
env.C_BattleNet.GetAccountInfoByID = function() return account end
function dialog.EditBox:HighlightText() self.selected = true end
function dialog.EditBox:SetNumeric(value) self.numeric = value end
function dialog.EditBox:SetMaxLetters(value) self.limit = value end
local function copyResult()
	equal(shownPopup, "BFL_COPY_TEXT", "Character names use the shared copy dialog")
	local spec, data, box = env.StaticPopupDialogs[shownPopup], popupArgs[3], dialog.EditBox
	box.selected, box.focused = false, false
	spec.OnShow(dialog, data)
	check(box.selected and box.focused, "Copy text is selected and focused")
	if box.SetReadOnly then check(box.readOnly, "Character name is read-only when supported") end
	local text = box:GetText()
	spec.OnHide(dialog, data)
	check(not box.readOnly and not data.value, "The next input is editable and no copy data remains")
	return text
end
local function copied(context, wrapper)
	buildCopy(context, wrapper)()
	return copyResult()
end
equal(copied({ bnetIDAccount = 42 }), "Ada-Lovelace", "Focused account copy omits the realm")
function dialog.EditBox:SetReadOnly(value) self.readOnly = value end
function dialog.EditBox:IsReadOnly() return self.readOnly == true end
equal(copied({ name = "Ada", surname = "Lovelace", server = "Realm" }), "Ada-Lovelace", "Context copy combines surname, not server")
env.C_FriendList.GetWhoInfo = function() return { fullName = "Ada-Lovelace" } end
equal(copied({ name = "Ada", whoIndex = 1 }, "WHO"), "Ada-Lovelace", "Who copy preserves the full surname")
regional = false
account.gameAccountInfo.characterName = "Ada"
equal(copied({ bnetIDAccount = 42 }), "Ada-Realm", "Traditional focused-account copy keeps the realm")
regional = true
account.gameAccountInfo = nil
equal(copied({ bnetIDAccount = 42 }), "Tag#1234", "Offline BattleTag fallback is not rewritten")

-- Test both replacement and fallback multi-account submenus using real callbacks.
local friends = { friendsList = { { type = "bnet", bnetAccountID = 42, gameAccounts = {
	{ clientProgram = "WoW", characterName = "Ada-Lovelace", realmName = "Realm" },
	{ clientProgram = "WoW", characterName = "Grace-Hopper", realmName = "OtherRealm" },
} } } }
function friends:GetFriendsForBackground() return self.friendsList end
function friends:BuildAccountDisplay(raw) return { text = raw.characterName, raw = raw } end
env.GetFriendsList = function() return friends end
env.BFL_IsOwnMenuContext = function(context) return context.bflOwn == true end
local function element(text)
	local value = { text = text, children = {} }
	function value:SetResponder(callback) self.callback = callback end
	function value:SetText(label) self.text = label end
	function value:CreateButton(label, callback)
		local child = element(label); child.callback = callback
		self.children[#self.children + 1] = child
		return child
	end
	return value
end
for _, replace in ipairs({ true, false }) do
	local root = element("root")
	local copy = replace and element("Copy Character Name") or nil
	root.elements = copy and { copy } or {}
	function root:EnumerateElementDescriptions() return ipairs(self.elements) end
	replaceCopy(nil, root, { bnetIDAccount = 42, bflOwn = true })
	local submenu = copy or root.children[1]
	equal(#submenu.children, 2, "Multi-account replacement/fallback retains both character choices")
	submenu.children[1].callback()
	equal(copyResult(), "Ada-Lovelace", "Multi-account choice copies the surname without the realm")
	submenu.children[2].callback()
	equal(copyResult(), "Grace-Hopper", "Each choice opens a fresh copy of the selected name")
end

-- The actual Remove Friend action uses fresh metadata and keeps the raw ID.
env.BFL_GetBNetAccountInfo = function() return { friendLevel = 2 } end
env.BFL_GetContextDisplayName = function() return "Alias" end
local addRemove = execute(between(legacy, "local function BFL_ShowRemoveWoWFriendPrompt(", "local function BFL_AddIgnoreOrBlockButton(") .. "\nreturn BFL_AddRemoveFriendButton", "remove friend menu")
local root = element("root")
local target = BFL.FriendActions.Capture({ type = "bnet", bnetAccountID = 42, battleTag = "Tag#1234" })
addRemove(root, { bnetIDAccount = 42, bflFriendAction = target }, true)
local removedID
env.BNRemoveFriend = function(id) removedID = id end
for _, test in ipairs({ { level = 3, prompt = "WoW friend: Alias" }, { level = 1, prompt = "BattleTag friend: Alias" },
	{ level = 2, prompt = "Real ID friend: Alias" } }) do
	account = { bnetAccountID = 42, isFriend = true, battleTag = target.tag, friendLevel = test.level, accountName = "Private Real Name" }
	root.children[1].callback()
	equal(shownPopup, "BFL_CONFIRM_REMOVE_BN_FRIEND", "Removal uses a guarded confirmation dialog")
	equal(popupArgs[1], test.prompt, "Fresh friend type selects the correct removal wording")
	equal(popupArgs[3], target, "Removal keeps the displayed identity until confirmation")
end
local confirm = env.StaticPopupDialogs.BFL_CONFIRM_REMOVE_BN_FRIEND.OnAccept
account.battleTag = "Replacement#1234"
confirm(nil, target)
equal(removedID, nil, "A replacement under the old numeric ID is never removed")
shownPopup = nil
root.children[1].callback()
equal(shownPopup, nil, "An old menu cannot open a removal prompt for the replacement")
account.battleTag = target.tag
confirm(nil, target)
equal(removedID, 42, "The same friend can be confirmed")

local addFavorite = execute(between(legacy, "local function BFL_AddFavoriteButton(", "local function BFL_ShowRemoveWoWFriendPrompt(")
	.. "\nreturn BFL_AddFavoriteButton", "favorite friend menu")
env.BFL_GetBNetAccountInfo = function(context) return context.accountInfo end
local favoriteChanges = 0
env.BNSetFriendFavoriteFlag = function(id, value)
	equal(id, target.id, "Favorite uses the verified account ID")
	equal(value, true, "Favorite sets the menu's requested state")
	favoriteChanges = favoriteChanges + 1
end
root = element("root")
account.isFavorite = false
do
	local pending = { bnetIDAccount = 42, accountInfo = account, bflFriendAction = false }
	addFavorite(root, pending)
	addRemove(root, pending, true)
	equal(#root.children, 0, "A menu opened without a verified friend cannot offer Favorite or Remove")
end
addFavorite(root, { bnetIDAccount = 42, bflFriendAction = target, accountInfo = account })
account.battleTag = "Replacement#1234"
root.children[1].callback()
equal(favoriteChanges, 0, "A reused numeric ID never favorites the replacement")
account.battleTag = target.tag
root.children[1].callback()
equal(favoriteChanges, 1, "The original contact can still be favorited")
-- Legacy character friends must use the API's exact name after the list changes.
local friendListSource = read(repo, "Modules/FriendsList.lua")
env.FriendsList = friends
BFL.modules.FriendsList = friends
execute(between(friendListSource, "function FriendsList:IsReadableInviteRecord(", "function FriendsList:GetGameAccountInviteRestriction("), "friend record guards")
execute(between(friendListSource, "function FriendsList:ResolveWoWFriendIndex(", "-- Resolve current friend data by stable UID"), "friend resolution")
function BFL:NormalizeWoWFriendName(name) return self.NormalizePlayerIdentityName(name, nil, "Realm") end
env.BFL_GetContextFullName = function(context) return context.name end
env.BFL_HasFriendListContext = function() return true end
env.ERR_FRIEND_NOT_FOUND = "Friend not found"
local removedName
local nativeResult = true
env.C_FriendList.RemoveFriend = function(name)
	removedName = name
	return nativeResult
end
local function characterRemoveCallback(name, guid)
	local menu = element("root")
	addRemove(menu, { name = name, bflFriendAction = BFL.FriendActions.Capture({ type = "wow", name = name, guid = guid }) }, false)
	return assert(menu.children[1].callback)
end

regional = false
titleEnabled = false
local rowsForRemoval = { { name = "Ada", guid = "Player-1" }, { name = "Grace-OtherRealm" } }
env.C_FriendList.GetNumFriends = function() return #rowsForRemoval end
env.C_FriendList.GetFriendInfoByIndex = function(index) return rowsForRemoval[index] end
env.StaticPopupDialogs.CONFIRM_REMOVE_WOW_FRIEND = {}
local remove = characterRemoveCallback("Ada-Realm", "Player-1")
rowsForRemoval[1], rowsForRemoval[2] = rowsForRemoval[2], rowsForRemoval[1]
remove()
equal(shownPopup, "BFL_CONFIRM_REMOVE_WOW_FRIEND", "Character removal uses a guarded confirmation")
equal(popupArgs[3].name, "Ada-Realm", "The prompt retains the full selected identity after the roster reorders")
equal(removedName, nil, "Opening the confirmation does not remove a friend")
rowsForRemoval[2].guid = "Player-2"
env.StaticPopupDialogs.BFL_CONFIRM_REMOVE_WOW_FRIEND.OnAccept(nil, popupArgs[3])
equal(removedName, nil, "A same-name character with a different GUID cannot be confirmed")
characterRemoveCallback("Grace-OtherRealm")()
equal(popupArgs[3].name, "Grace-OtherRealm", "A different realm remains part of the API name")

regional = true
rowsForRemoval[2] = { name = "Ada-Lovelace" }
characterRemoveCallback("Ada-Lovelace")()
equal(popupArgs[3].name, "Ada-Lovelace", "Regional character removal retains the full surname")
local errorCount = #errors
rowsForRemoval[2] = { name = secret }
shownPopup = nil
characterRemoveCallback("Ada-Lovelace")()
equal(shownPopup, nil, "A removed or unreadable character does not open a confirmation")
equal(#errors, errorCount + 1, "An unavailable character is reported")

env.StaticPopupDialogs.CONFIRM_REMOVE_WOW_FRIEND = nil
regional = false
rowsForRemoval[2] = { name = "Ada" }
characterRemoveCallback("Ada-Realm")()
equal(shownPopup, "BFL_CONFIRM_REMOVE_WOW_FRIEND", "Older clients retain the addon confirmation fallback")
equal(popupArgs[1], "Remove Ada from your friends list?", "The fallback shows the same character")
nativeResult = false
errorCount = #errors
env.StaticPopupDialogs.BFL_CONFIRM_REMOVE_WOW_FRIEND.OnAccept(nil, popupArgs[3])
equal(removedName, "Ada", "The fallback also keeps the raw friend-list identity")
equal(#errors, errorCount + 1, "The fallback reports the native API's failed removal")
regional = true
titleEnabled = true

-- Exercise the BFL callback with Blizzard's real note read and save handlers.
do
	local addNote = execute(between(legacy, "local function BFL_AddSetNoteButton(", "local function BFL_GetPopupEditBox(")
		.. "\nreturn BFL_AddSetNoteButton", "set note menu")
	local showPopup = env.StaticPopup_Show
	local observedNote, focus
	local editBox = {
		SetText = function(_, text) observedNote = text end,
		GetText = function() return observedNote end,
		SetFocus = function() focus = true end,
	}
	local noteDialog = { GetEditBox = function() return editBox end }
	local callbackRoot = element("root")
	addNote(callbackRoot, { name = "Ada-Realm" }, false)
	local editNote = assert(callbackRoot.children[1].callback)
	local savedName
	local available = true
	env.FriendsFrame = {}
	env.C_FriendList.GetFriendInfo = function(name)
		if available and name == "Ada" then return rowsForRemoval[2] end
	end
	env.C_FriendList.SetFriendNotes = function(name, note)
		local info = env.C_FriendList.GetFriendInfo(name)
		if not info then return false end
		savedName, info.notes = name, note
		return true
	end
	env.StaticPopup_Show = function(id, ...)
		showPopup(id, ...)
		env.StaticPopupDialogs[id].OnShow(noteDialog)
	end
	for _, client in ipairs({ { forever, "Mainline" }, { classic, "Classic" } }) do
		local prefix = "Blizzard_StaticPopup_Game/"
		local popupKey = 'StaticPopupDialogs["SET_FRIENDNOTE"]'
		execute(between(read(client[1], prefix .. "GameDialogDefs.lua"),
			popupKey .. " = {", 'StaticPopupDialogs["SET_BNFRIENDNOTE"]'), "Blizzard note dialog")
		execute(between(read(client[1], prefix .. client[2] .. "/GameDialogDefs.lua"),
			popupKey .. ".OnShow = ", "\nend;") .. "\nend;", "Blizzard note OnShow")
		regional, titleEnabled = false, false
		rowsForRemoval[2].notes = "Original note"
		observedNote, focus, savedName = nil, false, nil
		local beforeErrors = #errors
		editNote()
		equal(shownPopup, "SET_FRIENDNOTE", "The character note opens Blizzard's editor")
		equal(env.FriendsFrame.NotesID, "Ada", "The editor reads and writes by the raw API name")
		equal(observedNote, "Original note", "The existing note is populated without an OnShow error")
		check(focus, "The native editor focuses its input")
		equal(savedName, nil, "Opening the editor does not write a note")
		observedNote = "Edited note"
		env.StaticPopupDialogs.SET_FRIENDNOTE.OnAccept(noteDialog)
		equal(savedName, "Ada", "Accepting edits the selected character")
		equal(rowsForRemoval[2].notes, "Edited note", "Blizzard persists the new note")
		equal(#errors, beforeErrors, "A successful note edit does not show a red error")
	end
	available, shownPopup = false, nil
	editNote()
	equal(shownPopup, nil, "A missing lookup does not reach Blizzard's nil dereference")
	available = true
	editNote()
	equal(observedNote, "Edited note", "The note can be reopened when the lookup recovers")
	env.StaticPopup_Show, env.FriendsFrame = showPopup, nil
	env.C_FriendList.GetFriendInfo, env.C_FriendList.SetFriendNotes = nil, nil
	env.StaticPopupDialogs.SET_FRIENDNOTE = nil
	regional, titleEnabled = true, true
end

-- Modern and Legacy buttons both route through the shared opener.
check(read(repo, "BetterFriendlist_DeferredViews/MainWindow.xml"):find("BFL.ShowAddFriendDialog()", 1, true), "Legacy button routes through the shared opener")
check(read(repo, "BetterFriendlist_Classic.xml"):find("BFL.ShowAddFriendDialog()", 1, true), "Classic button routes through the same native opener")
env.FriendsUI = { GetContactChrome = function() return { action = "add_friend" } end }
execute(between(read(repo, "Modules/FriendsUI.lua"), "function FriendsUI:PerformContactAction()", "function FriendsUI:ApplyFriendsRestrictionState("), "Modern contact action")
before = nativeOpens
env.FriendsUI:PerformContactAction()
equal(nativeOpens, before + 1, "Modern contact action opens Blizzard's actual input")

-- Model row input routing while keeping Blizzard's click callback untouched.
local function TestNativeRowInput()
	local combat, streamer, chatLocked = false, false, false
	local messages, frames = {}, {}
	BFL.IsForever = true
	BFL.StreamerMode = { IsActive = function() return streamer end }
	env.InCombatLockdown = function() return combat end
	env.C_ChatInfo = { InChatMessagingLockdown = function() return chatLocked end }
	env.UIErrorsFrame.AddExternalErrorMessage = function(_, text) messages[#messages + 1] = text end
	env.DEFAULT_CHAT_FRAME = { AddMessage = function() error("The friend menu must not write to chat") end }
	env.STANDARD_TEXT_FONT = "Standard"
	env.Menu = { ModifyMenu = function() end }
	env.MenuUtil = { GetElementText = function() end, SetElementText = function() end }
	env.SetItemRef = function() end
	local mouseFocus
	env.GetMouseFoci = function() return mouseFocus and { mouseFocus } or {} end
	local nativeWhispers, nativeMenus = 0, 0
	local function nativeClick(_, _, _, button)
		if button == "LeftButton" then nativeWhispers = nativeWhispers + 1 end
		if button == "RightButton" then nativeMenus = nativeMenus + 1 end
	end
	local clickTimers = {}
	env.C_Timer = { NewTimer = function(seconds, callback)
		local timer = { seconds = seconds }
		function timer:Cancel() self.cancelled = true end
		function timer:Fire() if not self.cancelled then callback() end end
		clickTimers[#clickTimers + 1] = timer
		return timer
	end }
	local hasNativeHandler = true
	local routingTemplates = read(repo, "UI/NativeFriendMenu.xml")
	local function frame()
		local f = { scripts = {}, hooks = {}, level = 10, height = 40 }
		function f:SetScript(event, callback) self.scripts[event] = callback end
		function f:GetScript(event) return self.scripts[event] end
		function f:HookScript(event, callback) self.hooks[event] = callback; return true end
		function f:Show() self.shown = true end
		function f:Hide() self.shown = false end
		function f:IsShown() return self.shown end
		function f:IsVisible() return self.shown end
		function f:IsMouseOver() return self.underMouse ~= false end
		function f:EnableMouse(value)
			assert(self.template == "InlineHyperlinkFrameTemplate", "only the direct Blizzard link enables mouse input in Lua")
			self.mouse = value
		end
		function f:GetHeight() return self.height end
		function f:IsProtected() return self.protected or false end
		function f:SetParent(parent)
			assert(not self.parent and not self.shown and not self.font, "only unused, hidden frames may be attached")
			assert(not parent:IsProtected(), "never reparent into a protected row")
			self.parent = parent
		end
		function f:SetAllPoints(target) self.cover = target end
		function f:SetClipsChildren(value) self.clips = value end
		function f:GetFrameLevel() return self.level end
		function f:SetFrameLevel(level) self.level = level end
		function f:LockHighlight() self.highlighted = true end
		function f:UnlockHighlight() self.highlighted = false end
		function f:IsEnabled() return true end
		function f:SetButtonState(state, lock) self.buttonState, self.buttonStateLocked = state, lock end
		function f:RegisterForClicks() error("click registration must come from XML") end
		function f:RegisterForDrag(button) self.drag = button end
		function f:RegisterEvent(event) self[event] = true end
		function f:SetPassThroughButtons() error("mouse forwarding must come from XML") end
		function f:SetPropagateMouseMotion() error("mouse motion forwarding must come from XML") end
		function f:CreateFontString()
			local font = { points = {} }
			function font:SetJustifyH() end
			function font:SetJustifyV() end
			function font:SetWordWrap(value) self.wrap = value end
			function font:SetAlpha(value) self.alpha = value end
			function font:SetFont(_, size) self.size = size end
			function font:GetLineHeight() return self.size + 2 end
			function font:SetPoint(point, target, anchor, x, y)
				self.points[point] = { target = target, anchor = anchor, x = x or 0, y = y or 0 }
			end
			function font:SetFormattedText(format, ...)
				assert(self.size, "SetFormattedText: Font not set")
				self.format, self.args = format, { ... }
			end
			self.font = font
			return font
		end
		return f
	end
	local function templateAttributes(template)
		if template == "InlineHyperlinkFrameTemplate" then return { nativeLink = true } end
		local definition = template and routingTemplates:match('<[%w]+ name="' .. template .. '"[^>]+>')
		if not definition then return {} end
		local attributes = templateAttributes(definition:match('inherits="([^"]+)"'))
		for key, value in definition:gmatch('(%w+)="([^"]+)"') do attributes[key] = value end
		return attributes
	end
	env.CreateFrame = function(_, _, parent, template)
		local f = frame()
		f.parent = parent
		f.template = template
		local attrs = templateAttributes(template)
		f.pass, f.passLeft = (attrs.passThroughButtons or ""):match("^(%w+),?%s*(%w*)")
		if f.passLeft == "" then f.passLeft = nil end
		f.motion = attrs.propagateMouseInput == "Motion" or nil
		f.mouse = attrs.enableMouse == "true" or nil
		f.click = attrs.registerForClicks
		if attrs.nativeLink then
			if hasNativeHandler then f:SetScript("OnHyperlinkClick", nativeClick) end
		end
		frames[#frames + 1] = f
		return f
	end

	local friends = BFL:RegisterModule("FriendsList", {})
	function friends:UpdateSendMessageButton() end
	local whisperMode
	function friends:GetClickWhisperMode() return whisperMode end
	function friends:IsReadableInviteRecord(value) return type(value) == "table" and value ~= secret end
	function friends:GetReadableInviteField(value, key)
		if self:IsReadableInviteRecord(value) and not BFL:IsSecret(value[key]) then return value[key] end
	end
	local friendSource = read(repo, "Modules/FriendsList.lua")
	execute("local FriendsList = BFL:GetModule('FriendsList')\nlocal L = BFL.L\n"
		.. between(friendSource, "function FriendsList:ResolveStreamerAccountName(", "function FriendsList:IsStreamerModeActive(")
		.. [[
function FriendsList:GetDisplayName(friend)
	local db = BFL:GetModule("DB")
	local mode = db and db:Get("streamerModeNameFormat", "battletag")
	local nickname = mode == "nickname" and db:GetNickname(friend.uid)
	return self:ResolveStreamerAccountName(mode, friend.battleTag, nickname, friend.note, friend.characterName)
end]], "friend display identity")
	friends.HandleFriendWhisperClick = execute("local FriendsList = {}\n"
		.. between(friendSource, "function FriendsList:HandleFriendWhisperClick(", "-- Replace token case-insensitively")
		.. "\nreturn FriendsList.HandleFriendWhisperClick", "friend click whisper action")
	execute("local StreamerMode = BFL.StreamerMode\nlocal L = BFL.L\n" .. between(read(repo, "Modules/StreamerMode.lua"),
		"function StreamerMode:GetFriendMenuLabel(", "function StreamerMode:ApplyToggleButtonVisualState("), "Streamer Mode menu title")
	execute("local FriendsList = BFL:GetModule('FriendsList')\nlocal EMPTY_TABLE = {}\n"
		.. between(friendSource, "function FriendsList:SetButtonSelectionVisual(", "function FriendsList:BindFriendGroupAction("),
		"friend selection and hover visuals")
	local first = { type = "bnet", accountName = "Example", bnetAccountID = 42, battleTag = "First#1234",
		totalGameAccounts = 3, isOnline = false }
	local second = { type = "bnet", bnetAccountID = 91, battleTag = "Second#1234", friendLevel = 3 }
	local row = frame()
	row:Show()
	row.travelPassButton = frame()
	local liveAccounts = {
		[42] = { bnetAccountID = 42, battleTag = first.battleTag, accountName = first.accountName, isFriend = true },
		[91] = { bnetAccountID = 91, battleTag = second.battleTag, accountName = secret, isFriend = true },
		[76] = { bnetAccountID = 76, battleTag = "Broker#1234", accountName = "Native recipient", isFriend = true },
	}
	env.C_BattleNet.GetAccountInfoByID = function(id) return liveAccounts[id] end
	env.C_FriendList.GetFriendInfo = function(name) return { name = name } end
	BFL.GetWoWFriendInfo = env.C_FriendList.GetFriendInfo
	local afterRelease
	env.C_Timer.After = function(_, callback) afterRelease = callback end

	execute(read(repo, "Modules/NativeFriendMenu.lua"), "Modules/NativeFriendMenu.lua")
	local test = BFL:GetModule("NativeFriendMenu")
	local friend = first
	local rosterRenders = 0
	function friends:RenderDisplay()
		rosterRenders = rosterRenders + 1
		row.friendData = friend
		test:UpdateRow(friends, row, friend)
	end
	test:Initialize()
	friends:RenderDisplay()
	equal(env.SlashCmdList.BFLNATIVEWHISPER, nil, "the friend menu has no session command")
	equal(#frames, 4, "the first render attaches the native click layers")
	local events, hit, catch, leftCatch = table.unpack(frames)
	check(hit.shown and catch.shown, "offline multi-account rows use the same route")
	check(hit.mouse and catch.mouse, "both layers receive mouse input")
	equal(hit.template, "InlineHyperlinkFrameTemplate", "friend links use Blizzard's template directly")
	check(hit.cover == row and catch.cover == row, "click layers cover the actual friend row")
	check(hit:GetScript("OnHyperlinkClick") == nativeClick, "BFL leaves Blizzard's hyperlink handler intact")
	equal(hit.pass, nil, "the native template keeps its mouse routing")
	equal(catch.pass, "RightButton", "only right-click passes through the upper layer")
	check(catch.motion and row.level < hit.level and hit.level < catch.level, "mouse motion passes through the upper layer")
	check(row.travelPassButton.level > catch.level, "the invite control keeps its own click target")
	equal(catch.click, "LeftButtonUp", "left click keeps BFL's ordinary release behavior")
	equal(hit.font.wrap, false, "native hyperlink uses one line across the row")
	check(hit.clips and hit.cover == row, "the native hyperlink is clipped to its own row")
	local top, bottom = hit.font.points.TOPLEFT, hit.font.points.BOTTOMRIGHT
	check(top.target == hit and top.anchor == "TOPLEFT" and top.y == 0, "the link starts at the row's top edge")
	check(bottom.target == hit and bottom.anchor == "BOTTOMRIGHT" and bottom.y == 0, "the link ends at the row's bottom edge")
	equal(hit.font:GetLineHeight(), row.height, "the hyperlink uses font metrics to fit inside the row")
	row.height = 62
	hit:GetScript("OnSizeChanged")(hit, 350, row.height)
	equal(hit.font:GetLineHeight(), row.height, "the hyperlink follows row height changes after binding")
	equal(hit.font.alpha, 0, "native hyperlink is invisible")
	equal(hit.font.args[2], 42, "the row binds the correct account ID")
	mouseFocus = catch
	check(test:GetMenuFriend({ bnetIDAccount = "42" }, true) == row, "native link matches the active BFL row")
	equal(test:GetMenuFriend({ bnetIDAccount = 42, accountInfo = { battleTag = "Example#5678" } }, true), nil,
		"the native row rejects a conflicting full BattleTag")
	equal(test:GetMenuFriend({ bnetIDAccount = 91 }, true), nil, "the menu identity must match the current row")
	equal(test:GetMenuFriend({ bnetIDAccount = secret }, true), nil, "secret menu identities are not used")
	equal(test:GetMenuFriend({ bnetIDAccount = 42, chatFrame = {} }, true), nil, "a chat link is not a BFL row")
	equal(test:GetMenuFriend({ bnetIDAccount = 42, friendsList = 1 }, true), nil, "a Blizzard list row is not a BFL row")
	check(hit.font.format:find("BN_WHISPER", 1, true), "the Battle.net link uses Blizzard's Whisper context")
	equal(#messages, 0, "the default route requires no notification")
	local lookup = env.C_BattleNet.GetAccountInfoByID
	local lockChat = false
	env.C_ChatInfo = { InChatMessagingLockdown = function() return lockChat end }
	local resolvedID = first.bnetAccountID
	local accountInfo = { bnetAccountID = first.bnetAccountID, isFriend = true, accountName = "Example", battleTag = first.battleTag }
	env.BNet_GetBNetIDAccount = function() return resolvedID end
	env.C_BattleNet.GetAccountInfoByID = function(id)
		equal(id, first.bnetAccountID, "Direct whisper reads the selected account")
		return accountInfo
	end
	local destination
	env.ChatFrameUtil = {
		SendBNetTell = function(name) destination = name end,
		SendTell = function(name) destination = name end,
	}
	mouseFocus = nil
	check(test:OpenGamepadWhisper(first), "X opens Blizzard's Battle.net chat without mouse focus")
	equal(destination, "Example", "Blizzard receives the real account name")
	resolvedID = 91
	check(not test:OpenGamepadWhisper(first), "An ambiguous name cannot select another friend")
	resolvedID = 42
	accountInfo.battleTag = "Replacement#1234"
	check(not test:OpenGamepadWhisper(first), "The controller cannot whisper to a replacement at the displayed account ID")
	accountInfo.accountName, accountInfo.battleTag = secret, first.battleTag
	check(test:OpenGamepadWhisper(first), "A readable BattleTag can resolve to the exact friend")
	accountInfo.battleTag = secret
	check(not test:OpenGamepadWhisper(first), "No secret name flows into the ordinary chat helpers")
	lockChat = true
	check(not test:OpenGamepadWhisper(first), "The controller follows native chat lockdown")
	lockChat = false
	local character = { type = "wow", name = "Character-OtherRealm", connected = true }
	check(test:OpenGamepadWhisper(character), "X opens Blizzard chat for a character friend")
	equal(destination, character.name, "Blizzard receives the full character name")
	env.C_BattleNet.GetAccountInfoByID = lookup
	mouseFocus = catch

	local callbacks = {}
	for _, event in ipairs({ "OnEnter", "OnLeave", "OnClick", "OnDoubleClick", "OnDragStart", "OnDragStop" }) do
		row:SetScript(event, function(owner, button)
			check(owner == row, event .. " delegates to the original row")
			callbacks[event] = (callbacks[event] or 0) + 1
			if event == "OnDragStart" then return true end
		end)
	end
	catch:GetScript("OnEnter")(catch)
	check(row.highlighted, "hover highlights the friend row")
	equal(hit:GetScript("OnHyperlinkLeave"), nil, "leaving an invisible glyph cannot clear row hover")
	equal(callbacks.OnEnter, 1, "the catch layer alone owns hover")
	row:SetScript("OnClick", function(owner, button)
		check(owner == row and button == "LeftButton", "left release reaches the original row")
		callbacks.OnClick = (callbacks.OnClick or 0) + 1
		friends.selectedButton = row
		friends:SetButtonSelectionVisual(row, true)
	end)
	local down, up = catch:GetScript("OnMouseDown"), catch:GetScript("OnMouseUp")
	down(catch, "LeftButton")
	up(catch, "LeftButton")
	equal(callbacks.OnClick, 1, "the first mouse release selects immediately")
	equal(catch:GetScript("OnClick"), nil, "the button cannot dispatch the same selection twice")
	catch:GetScript("OnLeave")(catch)
	check(row.highlighted, "leaving the selected row preserves its highlight")
	friends.selectedButton = nil
	friends:SetButtonSelectionVisual(row, false)
	check(not row.highlighted, "clearing selection after leaving clears the highlight")

	down(catch, "LeftButton")
	for _, event in ipairs({ "OnDoubleClick", "OnDragStart", "OnDragStop" }) do
		catch:GetScript(event)(catch, "LeftButton")
		equal(callbacks[event], 1, event .. " preserves the normal BFL row action")
	end
	up(catch, "LeftButton")
	equal(callbacks.OnClick, 1, "releasing a drag does not select the row")

	hit.hooks.OnMouseDown(hit, "RightButton")
	local liveFirst = liveAccounts[42]
	liveAccounts[42] = { bnetAccountID = 42, battleTag = "Reused#1234", accountName = "New contact", isFriend = true }
	local _, _, stale = test:GetMenuFriend({ bnetIDAccount = 42 }, true)
	check(stale, "a known BFL hyperlink whose native account changed is flagged even before redraw")
	events.scripts.OnEvent(events, "BN_FRIEND_INFO_CHANGED")
	check(not hit.shown, "a roster update hides a held hyperlink whose account ID was reused")
	friend = { type = "bnet", bnetAccountID = 42, battleTag = "Reused#1234", accountName = "New contact" }
	friends:RenderDisplay()
	check(not hit.shown, "a held native link cannot be re-armed for the replacement")
	events.scripts.OnEvent(events, "GLOBAL_MOUSE_UP", "RightButton")
	check(not hit.shown and afterRelease, "the replacement waits until the native release has finished")
	local rendersBeforeRelease = rosterRenders
	afterRelease()
	check(hit.shown, "the refreshed contact can receive a new click")
	equal(rosterRenders, rendersBeforeRelease, "Releasing one blocked link does not repaint the roster")
	liveAccounts[42], friend = liveFirst, first
	friends:RenderDisplay()

	down(catch, "LeftButton")
	friend = second
	friends:RenderDisplay()
	up(catch, "LeftButton")
	equal(callbacks.OnClick, 1, "a recycled row cannot inherit a pending left press")
	equal(test:GetMenuFriend({ bnetIDAccount = 42 }, true), nil, "a recycled row does not match the old link")
	equal(#frames, 4, "reused rows reuse their click layers")
	equal(hit.font.args[2], 91, "the recycled row uses the new friend ID")
	check(rawequal(hit.font.args[1], secret), "a secret name goes directly into the native font formatter")
	row.bflGroupActionKey = "bnet_title_ABCD2345"
	test:UpdateRow(friends, row, friend)
	down(catch, "LeftButton")
	row.bflGroupActionKey = "bnet_title_ABCD2346"
	test:UpdateRow(friends, row, friend)
	up(catch, "LeftButton")
	equal(callbacks.OnClick, 1, "a changed contact link cancels the press even when its row and account ID are reused")
	row.bflGroupActionKey = nil
	friend = { type = "wow", name = "Example-Realm" }
	friends:RenderDisplay()
	equal(hit.font.args[1], "Example-Realm", "WoW-only friends use a native player link")
	check(test:GetMenuFriend({ name = "Example", surname = "Realm" }, false) == row, "native name splitting keeps the character identity")
	check(test:GetMenuFriend({ name = "Example", server = "Realm" }, false) == row, "Classic and Retail realm fields resolve the character")
	equal(test:GetMenuFriend({ name = "Example", server = "OtherRealm" }, false), nil, "same-name characters on another realm are distinct")
	test:UpdateRow(friends, row, { type = "bnet", bnetAccountID = secret })
	check(not hit.shown and not catch.shown, "unavailable identity hides both layers")
	local fallbackFriend, fallbackOwner
	env.GetFriendsList = function() return friends end
	execute(read(repo, "Modules/FriendSelection.lua"), "friend selection")
	execute(read(repo, "Modules/FriendSelectionMenu.lua"), "friend selection menu")
	env.IsShiftKeyDown, env.IsControlKeyDown = function() return false end, function() return false end
	env.PlaySound, env.SOUNDKIT = function() end, {}
	function BFL:OpenFriendMenuFallback(owner, target) fallbackOwner, fallbackFriend = owner, target end
	execute(between(read(repo, "BetterFriendlist.lua"), "function BetterFriendsList_Button_OnClick(", "function BetterFriendsList_Button_OnDoubleClick("),
		"friend row fallback click")
	env.BetterFriendsList_Button_OnClick(row, "RightButton")
	check(fallbackOwner == row and fallbackFriend == row.friendData, "a click that misses the link opens the BFL menu for the current row")
	do
		local reused = frame()
		local click = env.BetterFriendsList_Button_OnClick
		first.uid, second.uid = "bnet_First#1234", "bnet_Second#1234"
		friends.friendsList = { first, second }
		friends.activeProviderDisplayList = { { friend = first }, { friend = second } }
		reused.friendData, reused.bflGroupActionUID, reused.bflFriendAction = first, first.uid, BFL.FriendActions.Capture(first)
		click(reused, "LeftButton", true)
		reused.friendData, reused.bflGroupActionUID, reused.bflFriendAction = second, second.uid, BFL.FriendActions.Capture(second)
		click(reused, "LeftButton", true)
		equal(friends.selectedFriendUID, reused.friendData.uid, "A recycled row selects its new friend on the first click")
		click(reused, "LeftButton", true)
		equal(friends.selectedFriendUID, nil, "A second click on the same friend still clears the selection")
	end
	do
		local click = env.BetterFriendsList_Button_OnClick
		for _, mode in ipairs({ "ScrollBox", "Classic" }) do
			local first, duplicate, nextFriend, header = frame(), frame(), frame(), frame()
			local rows = { first, duplicate, nextFriend, header }
			if mode == "Classic" then
				friends.classicButtonPool = rows
			else
				friends.scrollBox = { GetFrames = function() return rows end }
			end
			local uid = "bnet_First#1234"
			local contact = { uid = uid, type = "bnet", bnetAccountID = 42, battleTag = "First#1234" }
			first.friendData, duplicate.friendData = contact, contact
			first.bflGroupActionUID, duplicate.bflGroupActionUID = uid, uid
			first.bflFriendAction = BFL.FriendActions.Capture(contact)
			duplicate.bflFriendAction = BFL.FriendActions.Capture(contact)
			nextFriend.friendData = { uid = "wow_Grace-Realm", type = "wow", name = "Grace-Realm" }
			nextFriend.bflFriendAction = BFL.FriendActions.Capture(nextFriend.friendData)
			friends.friendsList = { contact, nextFriend.friendData }
			friends.activeProviderDisplayList = { { friend = contact }, { friend = nextFriend.friendData } }
			nextFriend.bflGroupActionUID = nextFriend.friendData.uid
			duplicate.selectionHighlight = { SetShown = function(self, shown) self.shown = shown end }
			click(first, "LeftButton", true)
			-- A fresh render restores selection on each copy and remembers the last row.
			friends:SetButtonSelectionVisual(duplicate, true)
			friends.selectedButton = duplicate
			check(friends.selectedFriendAction == first.bflFriendAction, "The clicked row owns the selected action")
			duplicate.bflNativeHover = true
			click(nextFriend, "LeftButton", true)
			check(not first.bflSelected and not duplicate.bflSelected and nextFriend.bflSelected,
				mode .. " clears all old copies when changing friends")
			check(duplicate.highlighted and not duplicate.selectionHighlight.shown, "Native hover survives deselection")
			duplicate.bflNativeHover = nil
			click(first, "LeftButton", true)
			check(first.bflSelected and duplicate.bflSelected, mode .. " selects all copies of a friend")
			click(duplicate, "LeftButton", true)
			check(not first.bflSelected and not duplicate.bflSelected and not friends.selectedFriendUID,
				mode .. " toggles the same friend off from another group")
			click(duplicate, "LeftButton", true)
			first.friendData, first.bflGroupActionUID = nextFriend.friendData, nextFriend.bflGroupActionUID
			first.bflFriendAction = nextFriend.bflFriendAction
			friends:SetButtonSelectionVisual(first, false)
			click(first, "LeftButton", true)
			check(first.bflSelected and nextFriend.bflSelected and not duplicate.bflSelected,
				mode .. " follows the current identity on recycled rows")
			friends:ClearSelection()
			check(not first.bflSelected and not nextFriend.bflSelected and header.bflSelected == nil,
				mode .. " clears all copies without touching headers")
			friends.scrollBox, friends.classicButtonPool = nil, nil
		end
	end

	friend = first
	friends:RenderDisplay()
	combat = true
	events:GetScript("OnEvent")(events, "PLAYER_REGEN_DISABLED")
	check(hit.shown and catch.shown and not leftCatch.shown, "combat keeps right-click when click-to-whisper is off")
	equal(catch.pass, "RightButton", "the XML catch frame passes right-click")
	equal(catch.passLeft, nil, "the selection frame keeps left-click with BFL")
	local beforeMessages = #messages
	for _, mode in ipairs({ "single", "double" }) do
		whisperMode = mode
		friends:HandleFriendWhisperClick(friend, mode)
	end
	whisperMode = nil
	equal(#messages, beforeMessages, "combat click actions suppress the whisper error")
	equal(nativeWhispers, 0, "combat click actions do not open chat")
	mouseFocus = catch
	check(test:GetMenuFriend({ bnetIDAccount = 42 }, true) == row, "the fixed frame identifies the clicked friend in combat")
	local combatRow = frame()
	combatRow.friendData = first
	test:UpdateRow(friends, combatRow, first)
	local combatHit, combatCatch = frames[#frames - 2], frames[#frames - 1]
	check(combatHit.shown and combatCatch.shown, "a row first rendered in combat can bind its right-click")
	combat = false
	events:GetScript("OnEvent")(events, "PLAYER_REGEN_ENABLED")
	check(hit.shown and catch.shown, "native routing resumes as combat ends")
	do
		local start = #frames
		BFL.IsForever = false
		test:OnPlayerLogin()
		equal(#frames, start, "other clients keep lazy allocation")
		BFL.IsForever = true
		local previous = BFL:GetModule("FrameSettings")
		BFL:RegisterModule("FrameSettings", {
			GetLayoutKey = function() return "RetailTable" end,
			db = { mainFrameSize = { RetailTable = { height = 800 } } },
		})
		combat = true
		test:OnPlayerLogin()
		equal(#frames, start, "a reload in combat defers preparation")
		combat = false
		events:GetScript("OnEvent")(events, "PLAYER_REGEN_ENABLED")
		local ready = #frames
		check(ready - start >= 34 and ready - start <= 38, "prepare only one window of blank frames")
		for i = start + 1, ready do
			local blank = frames[i]
			check(not blank.shown and not blank.parent and not blank.font, "no target or visible row at login")
			equal(blank:GetScript("OnHyperlinkClick"), nativeClick, "the native handler is inherited before combat")
		end
		test:OnPlayerLogin()
		equal(#frames, ready, "preparation is one-shot")
		combat = true
		local fresh = frame()
		fresh.friendData = first
		test:UpdateRow(friends, fresh, first)
		equal(#frames, ready + 2, "first combat render only creates the two input catchers")
		local prepared = frames[ready]
		check(prepared.shown and prepared.parent == fresh and prepared.cover == fresh, "attach to the actual friend row")
		equal(prepared:GetScript("OnHyperlinkClick"), nativeClick, "the original Blizzard handler stays installed")
		equal(prepared.font.format, hit.font.format, "the player link format is unchanged")
		equal(prepared.font.args[2], 42, "bind the real account only on render")
		fresh.friendData = second
		test:UpdateRow(friends, fresh, second)
		equal(prepared.font.args[2], 91, "recycled rows keep their own frame and update the account")
		equal(#frames, ready + 2, "rebinding never takes another blank frame")
		local function renderNewRow(protected)
			local nextRow = frame()
			nextRow.protected, nextRow.friendData = protected, first
			test:UpdateRow(friends, nextRow, first)
			return nextRow
		end
		local protected = renderNewRow(true)
		equal(frames[#frames - 2].parent, protected, "protected rows keep direct allocation")
		for i = ready - 1, start + 1, -1 do
			local nextRow = renderNewRow(false)
			equal(frames[i].parent, nextRow, "each blank frame is used exactly once")
		end
		local extra = renderNewRow(false)
		equal(frames[#frames - 2].parent, extra, "rows beyond the reserve keep direct allocation")
		equal(frames[#frames - 2]:GetScript("OnHyperlinkClick"), nativeClick, "overflow keeps the native handler")
		combat = false
		BFL:RegisterModule("FrameSettings", previous)
	end
	mouseFocus = catch
	streamer = true
	test:UpdateRow(friends, row, friend)
	check(hit.shown and catch.shown, "Streamer Mode keeps the native right-click")
	local title = {}
	function title:AddInitializer(callback) self.initializer = callback end
	local titleRoot = { EnumerateElementDescriptions = function() return ipairs({ title }) end }
	local titleFrame = { fontString = { SetText = function(self, value) self.text = value end } }
	local whisperContext = { name = secret, bnetIDAccount = 42 }
	local originalDB = BFL:GetModule("DB")
	local format, nickname = "battletag", "Friend alias"
	BFL:RegisterModule("DB", { Get = function() return format end, GetNickname = function(_, uid)
		equal(uid, "bnet_Masked#1234", "menu title looks up the existing nickname by stable UID")
		return nickname
	end })
	friend.uid, friend.battleTag, friend.note = "bnet_Masked#1234", "Masked#1234", "Friend note"
	friend.friendLevel = env.Enum.BattleNetFriendLevel.RealID
	for _, example in ipairs({ { "battletag", "Masked" }, { "nickname", "Friend alias" }, { "note", "Friend note" } }) do
		format = example[1]
		test:MaskNativeMenuTitle(titleRoot, friend)
		titleFrame.fontString:SetText(whisperContext.name)
		title.initializer(titleFrame)
		equal(titleFrame.fontString.text, example[2], "the title uses the configured " .. format)
		check(rawequal(whisperContext.name, secret), "the title does not change the native recipient")
	end
	format, nickname = "nickname", ""
	title.initializer = nil
	test:MaskNativeMenuTitle(titleRoot, friend)
	title.initializer(titleFrame)
	equal(titleFrame.fontString.text, "Masked", "a missing nickname falls back to the short BattleTag for Real ID")
	friend.battleTag, friend.characterName = nil, "Character"
	test:MaskNativeMenuTitle(titleRoot, friend)
	title.initializer(titleFrame)
	equal(titleFrame.fontString.text, "Character", "a Real ID friend without a readable tag falls back to the character")
	friend.characterName = nil
	test:MaskNativeMenuTitle(titleRoot, friend)
	title.initializer(titleFrame)
	equal(titleFrame.fontString.text, BFL.L.UNKNOWN, "a Real ID name is kept private even without a tag or character")
	test:MaskNativeMenuTitle(titleRoot, nil, true)
	title.initializer(titleFrame)
	equal(titleFrame.fontString.text, BFL.L.UNKNOWN, "unreadable Battle.net context keeps a BFL row's Real ID name private")
	format = "battletag"
	title.initializer = nil
	test:MaskNativeMenuTitle(titleRoot, { type = "wow", name = "Character-Realm" })
	equal(title.initializer, nil, "a character without a BattleTag keeps Blizzard's character name")
	local originalLabel = BFL.StreamerMode.GetFriendMenuLabel
	streamer = false
	BFL.StreamerMode.GetFriendMenuLabel = function(_, contact) if contact == friend then return "5247" end end
	test:MaskNativeMenuTitle(titleRoot, friend, true)
	check(title.initializer, "Native masking replaces the menu title even with BFL Streamer Mode off")
	title.initializer(titleFrame)
	equal(titleFrame.fontString.text, "5247", "The native menu shows only the masked friend name")
	check(rawequal(whisperContext.name, secret), "Native masking preserves the whisper recipient")
	BFL.StreamerMode.GetFriendMenuLabel, streamer = originalLabel, true
	BFL.modules.DB = originalDB
	friend.battleTag = liveAccounts[42].battleTag
	mouseFocus = catch
	local chatLink = true
	env.IsModifiedClick = function(mode) return chatLink and mode == "CHATLINK" end
	events.scripts.OnEvent(events, "MODIFIER_STATE_CHANGED")
	check(not hit.shown, "Streamer Mode prevents a modified link click from exposing the name")
	chatLink = false
	events.scripts.OnEvent(events, "MODIFIER_STATE_CHANGED")
	check(hit.shown, "releasing the chat-link modifier restores the menu")
	chatLocked = true
	test:UpdateRow(friends, row, friend)
	check(hit.shown and catch.shown, "chat lockdown keeps the native friend menu link")
	check(test:GetMenuFriend({ bnetIDAccount = 42 }, true) == row, "chat lockdown keeps the native friend context")
	streamer, chatLocked = false, false
	friends:RenderDisplay()
	check(hit.shown and catch.shown, "the native route recovers after restrictions lift")
	BFL.IsForever = false
	BFL.IsMainline = true
	BFL.TOCVersion = 120105
	BFL.VERSION = "3.0.2"
	env.IsPublicTestClient = function() return false end
	friends:RenderDisplay()
	check(hit.shown and catch.shown, "Retail Live 12.1.5 enables native row input in the release build")
	check(test:GetMenuFriend({ bnetIDAccount = "42" }, true) == row, "Retail Live uses the native friend context")
	local nativeSelections = 0
	env.BetterFriendsList_Button_OnClick = function(target, button, skipWhisper)
		check(target == row and button == "LeftButton" and skipWhisper, "native single click selects without the legacy whisper")
		nativeSelections = nativeSelections + 1
	end
	local function click(button)
		local activeCatch = leftCatch.shown and leftCatch or catch
		if activeCatch.pass == button or activeCatch.passLeft == button then
			hit:GetScript("OnHyperlinkClick")(hit, nil, nil, button)
			hit.hooks.OnHyperlinkClick(hit, nil, nil, button)
		else
			down(activeCatch, button)
			up(activeCatch, button)
		end
	end
	local canWhisper = true
	BFL.CanSendWhisper = function() return canWhisper end
	whisperMode = "single"
	chatLocked = true
	test:RefreshClickRouting()
	check(leftCatch.shown and not catch.shown, "single-click mode uses the fixed frame that forwards both clicks")
	equal(leftCatch.passLeft, "LeftButton", "single-click mode passes the hardware click directly to Blizzard")
	do
		local savedClick, oldSelected = row:GetScript("OnClick"), row.bflSelected
		local received
		row:SetScript("OnClick", function(_, key) received = key end)
		for _, modifier in ipairs({ "IsControlKeyDown", "IsShiftKeyDown" }) do
			local original = env[modifier]
			env[modifier] = function() return true end
			test:RefreshClickRouting()
			check(catch.shown and not leftCatch.shown, modifier .. " prevents the native whisper link from consuming a selection")
			env[modifier] = original
		end
		friends.friendSelection = { count = 2 }
		row.bflSelected = false
		test:RefreshSelectionRouting(friends)
		local before = nativeWhispers
		click("LeftButton")
		equal(nativeWhispers, before, "clicking a third friend replaces the selection without a native whisper")
		equal(received, "LeftButton", "the unselected friend receives the ordinary selection click")
		check(catch.shown and catch.pass == "RightButton", "the unselected friend retains its native right-click menu")
		received = nil
		row.bflSelected = true
		test:RefreshSelectionRouting(friends)
		local multi = frames[#frames]
		check(multi.shown and not multi.pass and not leftCatch.shown and not catch.shown,
			"the selected row now owns right clicks above the native link")
		down(multi, "RightButton")
		up(multi, "RightButton")
		equal(received, "RightButton", "right click reaches the selection menu callback")
		received = nil
		down(multi, "RightButton")
		friends.friendSelection = nil
		row.bflSelected = oldSelected
		test:RefreshSelectionRouting(friends)
		up(multi, "RightButton")
		check(received == nil and not multi.shown and leftCatch.shown, "selection change cancels a held right click and restores native routing")
		row:SetScript("OnClick", savedClick)
	end
	combat = true
	events.scripts.OnEvent(events, "PLAYER_REGEN_DISABLED")
	check(leftCatch.shown and not catch.shown, "single-click remains routed in combat")
	local cursorX, isMouseDown = 0, true
	env.GetCursorPosition = function() return cursorX, 0 end
	env.IsMouseButtonDown = function() return isMouseDown end
	env.UIParent = { GetEffectiveScale = function() return 1 end }
	row:Show()
	hit.hooks.OnMouseDown(hit, "LeftButton")
	cursorX = 2
	events:GetScript("OnUpdate")(events)
	check(hit.shown, "Moving within the drag threshold leaves the native click intact")
	isMouseDown = false
	events.scripts.OnEvent(events, "GLOBAL_MOUSE_UP", "LeftButton")
	click("LeftButton")
	equal(nativeWhispers, 1, "one click reaches the native whisper handler in combat with chat lockdown")
	equal(nativeSelections, 1, "single click still updates the selection")
	isMouseDown = true
	mouseFocus = row.travelPassButton
	events.scripts.OnEvent(events, "GLOBAL_MOUSE_DOWN", "LeftButton")
	check(not events:GetScript("OnUpdate"), "The invite button does not start a row drag")
	mouseFocus = leftCatch
	events.scripts.OnEvent(events, "GLOBAL_MOUSE_DOWN", "LeftButton")
	check(events:GetScript("OnUpdate"), "A pass-through catch can start tracking without a native link mouse-down callback")
	events.scripts.OnEvent(events, "GLOBAL_REGION_MOUSE_DOWN", leftCatch, "LeftButton")
	cursorX = 24
	events:GetScript("OnUpdate")(events)
	equal(callbacks.OnDragStart, 2, "single-click mode preserves row dragging")
	check(not hit.shown, "A drag cancels the native hyperlink before the held button is released")
	friends:RenderDisplay()
	check(not hit.shown, "A row refresh cannot arm the native link during a drag")
	isMouseDown = false
	events.scripts.OnEvent(events, "GLOBAL_MOUSE_UP", "LeftButton")
	equal(callbacks.OnDragStop, 2, "single-click mode preserves drag release")
	check(afterRelease and not hit.shown, "The native link stays hidden until the release is finished")
	rendersBeforeRelease = rosterRenders
	afterRelease()
	check(hit.shown and not events:GetScript("OnUpdate"), "Drag release restores the whisper link and stops cursor polling")
	equal(rosterRenders, rendersBeforeRelease, "Drag release rearms only its affected row")
	isMouseDown = true
	events.scripts.OnEvent(events, "GLOBAL_REGION_MOUSE_DOWN", leftCatch, "LeftButton")
	check(events:GetScript("OnUpdate"), "The region event can start tracking independently of mouse focus")
	isMouseDown = false
	events.scripts.OnEvent(events, "GLOBAL_MOUSE_UP", "LeftButton")
	mouseFocus = catch
	streamer = true
	whisperMode = "double"
	test:RefreshClickRouting()
	local previousSelections = callbacks.OnClick
	click("LeftButton")
	equal(nativeWhispers, 1, "the first click selects without whispering")
	equal(callbacks.OnClick, previousSelections + 1, "the first click goes to BFL selection")
	check(leftCatch.shown and not catch.shown, "the first click arms the fixed left-click route in combat with Streamer Mode")
	equal(clickTimers[#clickTimers].seconds, 0.3, "the second click has a bounded window")
	catch:GetScript("OnLeave")(catch)
	check(leftCatch.shown, "switching catch frames does not cancel the pending whisper")
	catch:GetScript("OnDoubleClick")(catch, "LeftButton")
	equal(callbacks.OnDoubleClick, 1, "native double-click does not run BFL's old whisper callback")
	click("LeftButton")
	equal(nativeWhispers, 2, "the second hardware click opens one whisper in combat with Streamer Mode")
	check(catch.shown and not leftCatch.shown, "native dispatch immediately disarms the double-click window")
	click("LeftButton")
	clickTimers[#clickTimers]:Fire()
	check(catch.shown and not leftCatch.shown, "a late second click starts another selection sequence")
	click("LeftButton")
	leftCatch:GetScript("OnLeave")(leftCatch)
	check(catch.shown and not leftCatch.shown, "leaving the row cancels the second click")
	click("LeftButton")
	click("RightButton")
	check(catch.shown and not leftCatch.shown, "a right click cancels the second click without changing native right-click")
	click("LeftButton")
	chatLink = true
	events.scripts.OnEvent(events, "MODIFIER_STATE_CHANGED")
	check(not hit.shown and not leftCatch.shown, "the chat-link modifier hides the armed whisper in Streamer Mode")
	chatLink = false
	events.scripts.OnEvent(events, "MODIFIER_STATE_CHANGED")
	check(catch.shown and not leftCatch.shown, "releasing the modifier starts a new double-click sequence")
	click("LeftButton")
	friend = second
	friends:RenderDisplay()
	check(catch.shown and not leftCatch.shown, "rebinding the row cancels the pending whisper for the previous friend")
	friend = first
	friends:RenderDisplay()
	whisperMode = "single"
	canWhisper = false
	test:RefreshClickRouting()
	check(catch.shown and not leftCatch.shown, "an age restriction still prevents the native left-click route")
	canWhisper, chatLocked = true, false
	whisperMode = nil
	streamer = false
	combat = false
	test:RefreshClickRouting()

	local alt, shift = false, false
	env.IsAltKeyDown = function() return alt end
	env.IsShiftKeyDown = function() return shift end
	local brokerRow = frame()
	brokerRow.height = 1 -- LibQTip starts new rows at one pixel until UpdateLayout.
	local brokerFriend = {
		type = "bnet", bnetAccountID = 76, connected = true,
		accountName = "Display fallback", accountInfo = liveAccounts[76],
	}
	local brokerHover, brokerClicks = false, 0
	brokerRow:SetScript("OnEnter", function() brokerHover = true end)
	brokerRow:SetScript("OnLeave", function() brokerHover = false end)
	brokerRow:SetScript("OnMouseUp", function(_, button)
		brokerClicks = brokerClicks + 1
		check(button == "LeftButton" or button == "RightButton", "broker forwards the actual mouse button")
	end)
	streamer = true
	test:UpdateBrokerRow(brokerRow, brokerFriend)
	local brokerHit, brokerCatch, brokerLeftCatch, brokerBothCatch = table.unpack(frames, #frames - 3, #frames)
	check(brokerHit.shown and brokerBothCatch.shown, "the broker uses the native hit area")
	equal(brokerHit.template, "InlineHyperlinkFrameTemplate", "broker links use Blizzard's template directly")
	check(brokerHit:GetScript("OnHyperlinkClick") == nativeClick, "the broker keeps Blizzard's hyperlink handler")
	check(brokerHit.font.size > 0 and brokerHit.font.format, "a fresh broker row can bind its link before final tooltip layout")
	equal(brokerHit.font.args[1], "Native recipient", "the broker uses the API recipient for the native link")
	equal(brokerHit.font.args[2], 76, "the broker binds the clicked account ID")
	equal(brokerBothCatch.pass, "RightButton", "the broker right click goes to the native friend menu")
	equal(brokerBothCatch.passLeft, "LeftButton", "broker left click is independent of the friends list click setting")
	local function brokerClick(button)
		local activeCatch = brokerBothCatch.shown and brokerBothCatch
			or (brokerLeftCatch.shown and brokerLeftCatch) or (brokerCatch.shown and brokerCatch)
		if activeCatch and (activeCatch.pass == button or activeCatch.passLeft == button) then
			brokerHit:GetScript("OnHyperlinkClick")(brokerHit, nil, nil, button)
		elseif activeCatch then
			activeCatch:GetScript("OnMouseDown")(activeCatch, button)
			activeCatch:GetScript("OnMouseUp")(activeCatch, button)
		else
			brokerRow:GetScript("OnMouseUp")(brokerRow, button)
		end
	end
	local previousNativeMenus = nativeMenus
	brokerClick("LeftButton")
	brokerClick("RightButton")
	equal(nativeWhispers, 3, "the Friends Broker's left click opens one whisper in Streamer Mode")
	equal(nativeMenus, previousNativeMenus + 1, "the broker's native right click opens one menu")
	equal(brokerClicks, 0, "native dispatch does not also invoke a broker action")
	brokerHit:GetScript("OnSizeChanged")(brokerHit, 250, 27)
	equal(brokerHit.font:GetLineHeight(), 27, "the hit area follows LibQTip's final row height")
	brokerRow:Show()
	brokerBothCatch:GetScript("OnEnter")(brokerBothCatch)
	check(brokerHover, "the broker preserves tooltip row hover")
	brokerBothCatch:GetScript("OnLeave")(brokerBothCatch)
	check(not brokerHover, "leaving the overlay clears hover")
	mouseFocus = brokerBothCatch
	local menuRow, menuFriend = test:GetMenuFriend({ bnetIDAccount = 76 }, true)
	check(menuRow == brokerRow and menuFriend == brokerFriend, "the broker native menu receives BFL's friend actions")
	equal(test:GetMenuFriend({ bnetIDAccount = 42 }, true), nil, "the broker never extends a different friend's menu")

	local onEvent = events:GetScript("OnEvent")
	alt = true
	onEvent(events, "MODIFIER_STATE_CHANGED")
	check(not brokerHit.shown, "Alt-click keeps the broker invite action")
	brokerClick("RightButton")
	equal(brokerClicks, 1, "a captured right-click invokes the broker once")
	alt, shift = false, true
	onEvent(events, "MODIFIER_STATE_CHANGED")
	check(not brokerHit.shown, "Shift-click keeps the broker chat insertion")
	shift = false
	canWhisper = false
	test:RefreshClickRouting()
	check(brokerCatch.shown and not brokerBothCatch.shown, "unavailable whispers still allow the broker's right-click")
	brokerClick("LeftButton")
	equal(brokerClicks, 2, "the unavailable left-click is returned to the broker for feedback")
	canWhisper = true
	combat = true
	onEvent(events, "PLAYER_REGEN_DISABLED")
	check(brokerHit.shown and brokerBothCatch.shown, "combat keeps both broker click paths")
	local beforeCombatBroker = nativeWhispers
	brokerClick("LeftButton")
	equal(nativeWhispers, beforeCombatBroker + 1, "the Friends Broker opens one native whisper in combat with Streamer Mode")
	mouseFocus = brokerBothCatch
	check(test:GetMenuFriend({ bnetIDAccount = 76 }, true) == brokerRow, "combat still resolves the broker recipient")
	combat = false
	onEvent(events, "PLAYER_REGEN_ENABLED")
	check(brokerHit.shown and brokerBothCatch.shown, "broker clicks stay active after combat")

	brokerRow.hooks.OnHide(brokerRow)
	check(not brokerHit.shown and not brokerCatch.shown, "a released broker row has no overlay for the next header")
	equal(test:GetMenuFriend({ bnetIDAccount = 76 }, true), nil, "recycled rows do not retain the previous friend")
	local wowBrokerFriend = { type = "wow", name = "Example-Realm", connected = true }
	test:UpdateBrokerRow(brokerRow, wowBrokerFriend)
	equal(brokerHit.font.args[1], wowBrokerFriend.name, "a reused broker row binds the WoW character's full name")
	check(test:GetMenuFriend({ name = "Example", surname = "Realm" }, false) == brokerRow,
		"the reused row extends the WoW character menu")
	brokerRow.hooks.OnHide(brokerRow)
	mouseFocus = catch

	local sendMessage = frame()
	local sendEnters, sendLeaves = 0, 0
	sendMessage:SetScript("OnEnter", function() sendEnters = sendEnters + 1 end)
	sendMessage:SetScript("OnLeave", function() sendLeaves = sendLeaves + 1 end)
	local selected = first
	function friends:UpdateSendMessageButton()
		test:UpdateSendMessage(self, sendMessage, selected)
	end
	friends:UpdateSendMessageButton()
	local sendHit, sendCatch = frames[#frames - 1], frames[#frames]
	local sendPanel = { SendMessageButton = sendMessage }
	do
		local oldPanel, oldGet, oldIndex = env.BetterFriendsFrame, BFL.GetBNetFriendInfo, env.BNGetFriendIndex
		local oldResolve, oldUpdate = friends.ResolveSelectedFriend, friends.UpdateSendMessageButton
		local getAccount = env.C_BattleNet.GetAccountInfoByID
		env.BetterFriendsFrame = sendPanel
		function friends:ResolveSelectedFriend() return selected end
		function sendMessage:Enable() self.enabled = true end
		function sendMessage:Disable() self.enabled = false end
		execute("local FriendsList = BFL:GetModule('FriendsList')\n"
			.. between(friendSource, "function FriendsList:UpdateSendMessageButton()", "-- ============"), "Send Message button")
		env.BNGetFriendIndex = function(id) if id == 42 then return 1 end end
		BFL.GetBNetFriendInfo = function(index) if index == 1 then return liveAccounts[42] end end
		env.C_BattleNet.GetAccountInfoByID = function(id) if id ~= 42 then return getAccount(id) end end
		onEvent(events, "MODIFIER_STATE_CHANGED")
		check(hit.shown and sendHit.shown and sendMessage.enabled, "A verified roster entry keeps native links usable during a missing ID lookup")
		check(not BFL.FriendActions.Resolve(BFL.FriendActions.Capture(first)), "Other actions cannot use the native link fallback")
		env.C_BattleNet.GetAccountInfoByID = function() return secret end
		onEvent(events, "BN_FRIEND_INFO_CHANGED")
		check(not hit.shown and not sendHit.shown and not sendMessage.enabled, "A restricted lookup cannot fall back to roster data")
		env.C_BattleNet.GetAccountInfoByID = function() return { bnetAccountID = 42, isFriend = true, battleTag = "Other#1234" } end
		onEvent(events, "BN_FRIEND_INFO_CHANGED")
		check(not hit.shown and not sendHit.shown and not sendMessage.enabled, "A stale roster cannot override a changed identity")
		env.C_BattleNet.GetAccountInfoByID = getAccount
		local renders = rosterRenders
		row.friendData = second
		onEvent(events, "BN_FRIEND_INFO_CHANGED")
		check(not hit.shown, "A hidden link cannot rebind after the row changes hands without a render")
		row.friendData = first
		onEvent(events, "BN_FRIEND_INFO_CHANGED")
		check(hit.shown and sendHit.shown and sendMessage.enabled, "The same friend recovers both native links after an update")
		equal(rosterRenders, renders, "Link recovery does not require redrawing the entire list")
		env.BetterFriendsFrame, BFL.GetBNetFriendInfo, env.BNGetFriendIndex = oldPanel, oldGet, oldIndex
		friends.ResolveSelectedFriend, friends.UpdateSendMessageButton = oldResolve, oldUpdate
	end
	check(test:IsGamepadSendMessageControl(sendPanel, sendMessage), "Gamepad recognizes the real Send Message button")
	check(test:IsGamepadSendMessageControl(sendPanel, sendCatch), "Gamepad recognizes the passive mouse overlay")
	local hideSendCatch = sendCatch.Hide
	function sendCatch:Hide()
		local wasShown = self:IsShown()
		hideSendCatch(self)
		if wasShown then self:GetScript("OnHide")(self) end
	end
	check(sendHit.shown and sendCatch.shown, "Send Message uses the native link in Streamer Mode")
	equal(sendHit.template, "InlineHyperlinkFrameTemplate", "Send Message uses Blizzard's template directly")
	equal(sendCatch.pass, "LeftButton", "Send Message passes only the left click to Blizzard")
	equal(sendHit.font.args[2], 42, "Send Message binds the selected Battle.net account")
	check(sendHit:GetScript("OnHyperlinkClick") == nativeClick, "Send Message uses the inherited hardware handler")
	equal(sendCatch.motion, true, "Send Message keeps mouse motion reaching the native link")
	equal(sendHit.motion, nil, "the native link is the last mouse layer")
	equal(sendCatch:GetScript("OnMouseUp"), nil, "Send Message installs no addon mouse-up handler")
	sendCatch:GetScript("OnEnter")(sendCatch)
	check(sendMessage.highlighted, "hovering the native click layer highlights Send Message")
	equal(sendEnters, 1, "the real button receives its hover handler")
	check(events.GLOBAL_MOUSE_DOWN and events.GLOBAL_MOUSE_UP, "Send Message observes hardware press and release")
	onEvent(events, "GLOBAL_MOUSE_DOWN", "LeftButton")
	equal(sendMessage.buttonState, nil, "a click focused elsewhere does not push Send Message")
	mouseFocus = sendHit
	onEvent(events, "GLOBAL_MOUSE_DOWN", "RightButton")
	equal(sendMessage.buttonState, nil, "right clicks do not push Send Message")
	onEvent(events, "GLOBAL_MOUSE_UP", "RightButton")
	onEvent(events, "GLOBAL_MOUSE_DOWN", "LeftButton")
	equal(sendMessage.buttonState, "PUSHED", "a left press shows the real button's pressed state")
	check(sendMessage.buttonStateLocked, "the pressed state is held until release")
	local whispersBeforeSendMessage = nativeWhispers
	if sendCatch.motion and sendCatch.pass == "LeftButton" then
		sendHit:GetScript("OnHyperlinkClick")(sendHit, nil, nil, "LeftButton")
	end
	equal(nativeWhispers, whispersBeforeSendMessage + 1, "the modeled left click reaches Blizzard while Send Message is highlighted")
	mouseFocus = catch
	onEvent(events, "GLOBAL_MOUSE_UP", "LeftButton")
	equal(sendMessage.buttonState, "NORMAL", "releasing outside resets the press state")
	mouseFocus = sendCatch
	onEvent(events, "GLOBAL_MOUSE_DOWN", "LeftButton")
	equal(sendMessage.buttonState, "PUSHED", "pressing the upper mouse layer also shows the animation")
	selected = wowBrokerFriend
	friends:UpdateSendMessageButton()
	equal(sendHit.font.args[1], selected.name, "changing selection immediately rebinds Send Message")
	check(sendMessage.highlighted, "rebinding a valid recipient preserves hover")
	sendCatch:GetScript("OnLeave")(sendCatch)
	check(not sendMessage.highlighted, "leaving the native click layer clears the highlight")
	equal(sendMessage.buttonState, "NORMAL", "leaving clears the press even before release")
	equal(sendLeaves, 1, "the real button receives its leave handler")
	sendCatch:GetScript("OnEnter")(sendCatch)
	onEvent(events, "GLOBAL_MOUSE_DOWN", "LeftButton")
	selected = { type = "bnet", accountName = "Example", bnetAccountID = 42, connected = false, friendLevel = 3,
		battleTag = first.battleTag }
	friends:UpdateSendMessageButton()
	check(not sendHit.shown and not sendCatch.shown, "an offline Title friend cannot be whispered from Send Message")
	check(not sendMessage.highlighted, "hiding the click layer clears the highlight")
	equal(sendMessage.buttonState, "NORMAL", "hiding a pressed click layer releases its button")
	equal(sendLeaves, 2, "hiding forwards leave exactly once")
	BFL.IsForever = true
	friends:UpdateSendMessageButton()
	check(sendHit.shown and sendCatch.shown, "Forever leaves offline Title Friend whisper routing to Blizzard")
	equal(sendHit.font.args[2], selected.bnetAccountID, "Forever binds the offline Title Friend's account")
	BFL.IsForever = false
	selected.connected = true
	friends:UpdateSendMessageButton()
	check(sendHit.shown and sendCatch.shown, "an online Title friend can be whispered")
	chatLocked = true
	friends:UpdateSendMessageButton()
	check(sendHit.shown and sendCatch.shown, "Send Message keeps the native link during chat lockdown")
	chatLocked = false
	selected = first
	friends:UpdateSendMessageButton()
	combat = true
	onEvent(events, "PLAYER_REGEN_DISABLED")
	check(sendHit.shown and sendCatch.shown, "combat keeps the Send Message click target")
	local beforeCombatMessage = nativeWhispers
	sendHit.scripts.OnHyperlinkClick(sendHit, nil, nil, "LeftButton")
	equal(nativeWhispers, beforeCombatMessage + 1, "Send Message opens the native whisper in combat with Streamer Mode")
	combat = false
	onEvent(events, "PLAYER_REGEN_ENABLED")
	check(sendHit.shown and sendCatch.shown, "Send Message remains active after combat")
	selected = nil
	friends:UpdateSendMessageButton()
	check(not sendHit.shown and not sendCatch.shown, "deselecting clears the previous Send Message recipient")

	local whoAction, control = "whisper", false
	env.IsControlKeyDown = function() return control end
	BFL:RegisterModule("WhoFrame", { GetSetting = function() return whoAction end })
	local whoRow = frame()
	whoRow:Show()
	whoRow.info = { fullName = "WhoOne-Realm" }
	local selections, whoMenus, doubleClicks = 0, 0, 0
	whoRow:SetScript("OnClick", function(_, button)
		if button == "LeftButton" then selections = selections + 1 else whoMenus = whoMenus + 1 end
	end)
	whoRow:SetScript("OnDoubleClick", function() doubleClicks = doubleClicks + 1 end)
	combat, streamer = true, true
	test:UpdateRow(friends, whoRow, whoRow.info, true)
	local whoHit, whoCatch, whoLeftCatch = table.unpack(frames, #frames - 2, #frames)
	equal(whoHit.template, "InlineHyperlinkFrameTemplate", "Who links use Blizzard's template directly")
	local function pressWho(button)
		local activeCatch = whoLeftCatch.shown and whoLeftCatch or whoCatch
		activeCatch.scripts.OnMouseDown(activeCatch, button)
		activeCatch.scripts.OnMouseUp(activeCatch, button)
	end
	equal(whoCatch.pass, nil, "Who catches the first left click and keeps the custom right-click menu")
	local beforeWho = nativeWhispers
	pressWho("LeftButton")
	equal(selections, 1, "the first Who click selects")
	equal(nativeWhispers, beforeWho, "selecting a Who result does not open chat")
	check(whoLeftCatch.shown and not whoCatch.shown, "the next Who left click goes to Blizzard in combat with Streamer Mode")
	equal(whoLeftCatch.pass, "LeftButton", "Who still owns right-click while waiting for the second click")
	equal(whoHit.font.args[1], "WhoOne-Realm", "Who targets the complete result name")
	whoHit.scripts.OnHyperlinkClick(whoHit, nil, nil, "LeftButton")
	whoHit.hooks.OnHyperlinkClick(whoHit, nil, nil, "LeftButton")
	equal(nativeWhispers, beforeWho + 1, "the next click opens exactly one native whisper")
	check(whoCatch.shown and not whoLeftCatch.shown, "the next Who sequence starts with selection again")
	pressWho("RightButton")
	equal(whoMenus, 1, "Who right click still opens its own menu")
	control = true
	test:RefreshClickRouting()
	pressWho("LeftButton")
	check(not whoLeftCatch.shown, "Ctrl search does not arm Whisper")
	control = false
	whoAction = "invite"
	test:RefreshClickRouting()
	pressWho("LeftButton")
	whoCatch.scripts.OnDoubleClick(whoCatch, "LeftButton")
	equal(doubleClicks, 1, "the Invite double click reaches Who's existing handler")
	check(not whoLeftCatch.shown, "Invite keeps the left click on the row")
	whoAction = "whisper"
	test:RefreshClickRouting()
	pressWho("LeftButton")
	whoRow.info = { fullName = "WhoTwo-Realm" }
	test:UpdateRow(friends, whoRow, whoRow.info, true)
	check(whoCatch.shown and not whoLeftCatch.shown, "recycling a result cancels the old Who click sequence")
	equal(whoHit.font.args[1], "WhoTwo-Realm", "the recycled result targets its own name")
	chatLocked = true
	test:RefreshClickRouting()
	check(whoHit.shown, "Who keeps its native target during chat lockdown")
	chatLocked = false
	combat = false
	onEvent(events, "PLAYER_REGEN_ENABLED")
	check(whoHit.shown, "Who keeps the current target in Streamer Mode after combat")
	streamer = false

	combat, streamer = true, true
	local personalLookup = BFL.GetWoWFriendInfo
	BFL.GetWoWFriendInfo = function() return nil end
	BFL.GetGuildRosterInfo = function(index)
		if index == 4 then return "GuildOnly-Realm", nil, nil, nil, nil, nil, nil, nil, true end
	end
	test:UpdateBrokerRow(brokerRow, { type = "wow", name = "GuildOnly-Realm", guildIndex = 4, connected = true }, true)
	check(brokerLeftCatch.shown, "Guild Broker keeps its native whisper in combat with Streamer Mode")
	equal(brokerLeftCatch.pass, "LeftButton", "Guild Broker only passes its left click to the native link")
	check(not brokerLeftCatch.passLeft, "Guild Broker keeps right-click available to its guild menu")
	local beforeGuildBroker = nativeWhispers
	brokerHit.scripts.OnHyperlinkClick(brokerHit, nil, nil, "LeftButton")
	equal(nativeWhispers, beforeGuildBroker + 1, "Guild Broker left click opens the native whisper in Streamer Mode")
	mouseFocus = brokerHit
	equal(test:GetMenuFriend({ name = "Example", surname = "Realm" }, false), nil, "a Guild Broker row is not a native friend-menu source")
	alt = true
	test:RefreshBrokerRouting()
	check(not brokerHit.shown, "Guild Broker keeps its Alt-click invite")
	alt = false
	shift = true
	test:RefreshBrokerRouting()
	check(not brokerHit.shown, "Guild Broker keeps its Shift-click name insertion")
	shift = false
	brokerRow.hooks.OnHide(brokerRow)
	check(not brokerHit.shown, "releasing a Guild Broker row removes the last native recipient")
	BFL.GetWoWFriendInfo = personalLookup
	BFL.GetGuildRosterInfo = nil
	combat = false

	local menuButton, menu = frame(), { closes = 0 }
	menuButton.height = 0 -- Blizzard may run initializers before the final layout.
	menuButton:Show()
	menuButton:SetScript("OnEnter", function(button) button.highlighted = true end)
	menuButton:SetScript("OnLeave", function(button) button.highlighted = false end)
	function menu:Close() self.closes = self.closes + 1 end
	local menuElement
	local root = { CreateButton = function(_, label, callback)
		menuElement = { label = label, callback = callback, initializers = {} }
		function menuElement:SetEnabled(enabled) self.enabled = enabled end
		function menuElement:AddInitializer(initializer) self.initializers[#self.initializers + 1] = initializer end
		function menuElement.init(button, description, owner)
			for _, initializer in ipairs(description.initializers) do initializer(button, description, owner) end
		end
		function menuElement:Pick(context, key)
			local response = self.callback(nil, { context = context, buttonName = key }, menu)
			if not env.MenuResponse or response ~= env.MenuResponse.Open then menu:Close() end
		end
		function menuElement:AddResetter(resetter) self.reset = resetter end
		return menuElement
	end }
	BFL.PopulateSimpleMenu(root, { { type = "whisper", text = "Whisper", whisperTarget = "GuildOne-Realm" } })
	equal(menuElement.label, "Whisper", "guild action registers a visible menu entry")
	menuElement.init(menuButton, menuElement, menu)
	local menuHit, menuCatch = frames[#frames - 1], frames[#frames]
	check(menuHit.shown and menuCatch.shown and menuCatch.motion, "Guild menu Whisper uses the native link in Streamer Mode")
	equal(menuCatch.pass, "LeftButton", "the menu hover layer passes left clicks through")
	menuCatch.scripts.OnEnter(menuCatch)
	check(menuButton.highlighted, "entering the Whisper hit area highlights the visible menu item")
	menuCatch.scripts.OnLeave(menuCatch)
	check(not menuButton.highlighted, "leaving the Whisper hit area clears the menu highlight")
	equal(menuHit.scripts.OnHyperlinkClick, nativeClick, "the menu link inherits the native handler")
	equal(menuHit.font.args[1], "GuildOne-Realm", "the menu link targets the guild character and realm")
	local beforeGuildMenu = nativeWhispers
	menuHit.scripts.OnHyperlinkClick(menuHit, nil, nil, "LeftButton")
	menuHit.hooks.OnHyperlinkClick(menuHit, nil, nil, "LeftButton")
	equal(nativeWhispers, beforeGuildMenu + 1, "guild menu Whisper opens Blizzard chat")
	equal(menu.closes, 1, "the menu closes after the native action")
	menuElement.reset(menuButton)
	check(not menuHit.shown and not menuCatch.shown, "the released menu item has no stale click or hover area")
	menuHit.hooks.OnHyperlinkClick(menuHit, nil, nil, "LeftButton")
	equal(menu.closes, 1, "a released menu link cannot act on its old menu")
	test:AddCharacterWhisperMenuItem(root, "GuildTwo-Realm", "Whisper")
	menuElement.init(menuButton, menuElement, menu)
	equal(frames[#frames - 1], menuHit, "a pooled menu item reuses its native link frame")
	equal(frames[#frames], menuCatch, "a pooled menu item reuses its hover frame")
	equal(menuHit.font.args[1], "GuildTwo-Realm", "a pooled menu item uses the new recipient")
	chatLocked = true
	test:RefreshClickRouting()
	check(menuHit.shown and menuCatch.shown, "the menu keeps its native Whisper link during chat lockdown")
	canWhisper = false
	test:RefreshClickRouting()
	check(not menuHit.shown and not menuCatch.shown, "an age restriction still hides the menu Whisper link")
	canWhisper, chatLocked = true, false
	menuElement.reset(menuButton)
	combat, streamer = true, true
	test:AddCharacterWhisperMenuItem(root, "WhoMenu-Realm", "Whisper")
	menuElement.init(menuButton, menuElement, menu)
	check(menuHit.shown and menuCatch.shown, "Who menu Whisper works in combat with Streamer Mode")
	equal(menuHit.font.args[1], "WhoMenu-Realm", "Who menu Whisper binds the selected character")
	local beforeWhoMenu = nativeWhispers
	menuHit.scripts.OnHyperlinkClick(menuHit, nil, nil, "LeftButton")
	menuHit.hooks.OnHyperlinkClick(menuHit, nil, nil, "LeftButton")
	equal(nativeWhispers, beforeWhoMenu + 1, "Who menu Whisper opens Blizzard chat once")
	menuElement.reset(menuButton)
	function menuHit:IsVisible() return self:IsShown() and menuButton:IsVisible() end
	for index = 1, 8 do
		local name = "WhoResult" .. index .. "-Realm"
		menuButton:Hide()
		menuButton.height = 1
		test:AddCharacterWhisperMenuItem(root, name, "Whisper")
		menuElement.init(menuButton, menuElement, menu)
		-- A pooled row can pass through the native 1x1 reference size while hidden.
		menuHit:GetScript("OnSizeChanged")(menuHit, 1, 1)
		menuButton.height = 20
		menuButton:Show()
		-- A hidden size change need not be reported again when the menu becomes visible.
		local onShow = menuHit:GetScript("OnShow")
		if onShow then onShow(menuHit) end
		check(menuHit.font:GetLineHeight() > 10, "a reused Whisper link fills the visible row after the temporary size")
		equal(menuHit.font.args[1], name, "the reused native hyperlink targets the current result")
		equal(menuHit:GetScript("OnHyperlinkClick"), nativeClick, "the inherited hyperlink handler stays intact")
		check(menuHit:IsVisible() and menuCatch.shown, "the native click layers are ready")
		menuButton.height = 1
		menuHit:GetScript("OnSizeChanged")(menuHit, 1, 1)
		check(menuHit.font:GetLineHeight() > 10, "a temporary size does not shrink the active hyperlink")
		menuButton.height = 24
		menuHit:GetScript("OnSizeChanged")(menuHit, 148, 24)
		equal(menuHit.font:GetLineHeight(), 24, "the native hyperlink still follows a real visible resize")
		local before = nativeWhispers
		menuHit.scripts.OnHyperlinkClick(menuHit, nil, nil, "LeftButton")
		menuHit.hooks.OnHyperlinkClick(menuHit, nil, nil, "LeftButton")
		equal(nativeWhispers, before + 1, "Whisper dispatches once through the native hyperlink")
		menuElement.reset(menuButton)
	end
	test:AddFriendWhisperMenuItem(root, first, false, "Whisper")
	menuElement.init(menuButton, menuElement, menu)
	check(menuHit.shown and menuCatch.shown, "an explicit BFL friend-menu whisper works in combat with Streamer Mode")
	equal(menuHit.font.args[2], first.bnetAccountID, "the fallback whisper still binds the actual Battle.net friend")
	menuElement.reset(menuButton)
	combat, streamer = false, false

	BFL.IsForever = true
	env.GAMEPAD_FACE_BOTTOM, env.MenuInputContext, env.MenuResponse = "PAD1", { MouseButton = 1 }, { Open = 2 }
	BFL:RegisterModule("ForeverGamepad", {
		IsActive = function() return true end,
		OwnsMenu = function(_, owner) return owner == menu end,
		WhisperFromMenu = function(_, owner, target, isCharacterContext)
			equal(owner, menu, "Controller uses the original menu responder")
			return test:OpenGamepadWhisper(target, isCharacterContext)
		end,
	})
	mouseFocus = nil
	local previousHandler = function() error("Unexpected fallback click") end
	menuButton.OnSmartNavClick = previousHandler
	local savedSetItemRef = env.SetItemRef
	env.SetItemRef = nil
	test:AddCharacterWhisperMenuItem(root, "WhoController-Realm", "Whisper")
	menuElement.init(menuButton, menuElement, {})
	equal(menuButton.OnSmartNavClick, previousHandler, "The controller handler is scoped to menus owned by BFL")
	menuElement.init(menuButton, menuElement, menu)
	local beforeControllerMenu = menu.closes
	lockChat = true
	menuButton:OnSmartNavClick()
	equal(menu.closes, beforeControllerMenu, "Chat lockdown leaves the menu open")
	lockChat = false
	menuButton:OnSmartNavClick()
	equal(destination, "WhoController-Realm", "A opens a direct Blizzard Whisper without the mouse layer")
	equal(menu.closes, beforeControllerMenu + 1, "The native menu response handles successful close")
	menuElement.reset(menuButton)
	equal(menuButton.OnSmartNavClick, previousHandler, "Reset restores the original controller handler")
	env.SetItemRef = savedSetItemRef
	BFL.modules.ForeverGamepad = nil
	BFL.IsForever = false

	local function createGuildBroker(tooltip)
		local factory = execute("return function(tooltip)\nlocal GuildBroker = {}\n"
			.. "\nlocal viewState = { tooltip = tooltip }; BFL.QTip = LQT\n"
			.. between(read(repo, "Modules/GuildBroker.lua"), "function GuildBroker:OpenMemberContextMenu(", "function GuildBroker:SetPreviewData(")
			.. "\nreturn GuildBroker end", "Guild Broker context menu handoff")
		return factory(tooltip)
	end
	local brokerTooltip = frame()
	brokerTooltip:Show()
	local guildBroker = createGuildBroker(brokerTooltip)
	local guildMenuOpened
	BFL:RegisterModule("GuildActions", { ShowMemberMenu = function(_, owner, member)
		check(brokerTooltip:IsShown(), "the broker remains available while constructing its menu")
		check(owner == env.UIParent and member == wowBrokerFriend, "the broker menu owns the intended recipient independently of its tooltip")
		return guildMenuOpened
	end })
	check(not guildBroker:OpenMemberContextMenu(wowBrokerFriend) and brokerTooltip:IsShown(), "a failed menu leaves the broker open")
	guildMenuOpened = true
	check(guildBroker:OpenMemberContextMenu(wowBrokerFriend) and not brokerTooltip:IsShown(), "a successful guild menu replaces the tooltip")

	test:ShowWhisperUnavailable()
	equal(messages[#messages], BFL.L.NATIVE_WHISPER_UNAVAILABLE, "missing links give visible whisper feedback")
	mouseFocus = catch

	for _, build in ipairs({ 120107, 50504, 11509, 20506 }) do
		BFL.TOCVersion, BFL.IsMainline = build, build == 120107
		check(test:IsSupported(), "the native route is capability-based for " .. build)
		friends:RenderDisplay()
		check(hit.shown and catch.shown, "the same click layers are attached for " .. build)
		check(test:GetMenuFriend({ bnetIDAccount = "42" }, true) == row, "the native friend identity resolves for " .. build)
	end
	BFL.IsForever = true
	local modifyMenu = env.Menu.ModifyMenu
	env.Menu.ModifyMenu = nil
	friends:RenderDisplay()
	check(not hit.shown, "a missing menu extension API gives clicks back to the BFL menu")
	env.Menu.ModifyMenu = modifyMenu
	local setItemRef = env.SetItemRef
	env.SetItemRef = nil
	check(not test:IsSupported(), "a missing link dispatcher disables the native route")
	env.SetItemRef = setItemRef
	hasNativeHandler = false
	local incompleteRow = frame()
	local countBefore = #frames
	test:UpdateRow(friends, incompleteRow, first)
	equal(#frames, countBefore + 1, "an incomplete hyperlink template cannot attach an input layer")
	check(not frames[#frames].shown, "an incomplete hyperlink template remains hidden")
	test:UpdateRow(friends, incompleteRow, first)
	equal(#frames, countBefore + 1, "incomplete templates are not recreated on each row refresh")
end
TestNativeRowInput()

-- The native extension keeps Blizzard's Invite and Whisper responders.
do
	local actions = {
		BFL_AddSetNoteButton = "Note",
		BFL_AddSetCustomTitleFriendNameButton = "Title name",
		BFL_AddUpgradeTitleFriendButton = "BattleTag request",
		BFL_AddViewBNetFriendsButton = "View friends",
		BFL_AddFavoriteButton = "Favorite",
		BFL_AddRafSummonButton = "Summon",
		BFL_AddViewHousesButton = "View houses",
		BFL_AddIgnoreOrBlockButton = "Block",
		BFL_AddRemoveFriendButton = "Remove",
		BFL_AddReportButtons = "Report",
	}
	for fn, label in pairs(actions) do
		env[fn] = function(root) root:CreateButton(label) end
	end
	env.BFL_ReplaceCopyNameButton = function(_, root) root:CreateButton("Copy name") end
	local groupActionKey
	env.AddGroupsToFriendMenu = function(_, root, context, verified)
		equal(verified.uid, context.uid, "feature actions receive the verified friend")
		groupActionKey = context.bflGroupActionKey
		root:CreateButton("BetterFriendlist")
	end
	env.BFL_FirstSafeText = function(...)
		for index = 1, select("#", ...) do
			local value = select(index, ...)
			if not BFL:IsSecret(value) and value and value ~= "" then return value end
		end
	end
	env.MenuUtil = {
		GetElementText = function(entry) return entry.text end,
		SetElementText = function(entry, value) entry.text = value end,
	}
	env.MenuResponse = { Open = "open" }
	env.PARTY_INVITE, env.REQUEST_INVITE = "Invite", "Request to Join"
	env.WHISPER, env.ADD_FAVORITE_STATUS = "Whisper", "Add Favorite"
	BFL.L.INVITE_ACCOUNT_PICKER_TITLE = "Invite Character"
	local inCombat, targetInParty, targetAcceptsRequest = false, false, true
	env.InCombatLockdown = function() return inCombat end
	BFL.IsGUIDInGroup = function() return targetInParty end
	env.GetDisplayedInviteType = function(guid)
		return guid == "request-guid" and targetAcceptsRequest and "REQUEST_INVITE" or "INVITE"
	end
	local calls, lastAccount, failure = {}, nil, nil
	env.FriendsFrame_InviteOrRequestToJoin = function() error("BFL fallback called Blizzard's UI wrapper") end
	env.BNRequestInviteFriend = function(id) calls[#calls + 1] = { "request", id } end
	BFL.BNInviteFriend = function(id) calls[#calls + 1] = { "invite", id }; return true end
	env.UIErrorsFrame.AddExternalErrorMessage = function(_, reason) failure = reason end
	local allowed, onlyOnline = true, true
	local friend = { type = "bnet", uid = "bnet_Tag#1234", bnetAccountID = 42, index = 3, accountName = "Friend",
		battleTag = "Tag#1234", connected = true, totalGameAccounts = 1 }
	local matching = { text = "Match", playerGuid = "request-guid", gameAccountID = 5, isInvitable = true }
	local blocked = { text = "Mismatch", playerGuid = "invite-guid", gameAccountID = 6, isInvitable = false, restrictionText = "Different ruleset" }
	local entries = { blocked }
	local liveTag = friend.battleTag
	local function LiveAccount() return { bnetAccountID = 42, battleTag = liveTag, isFriend = true } end
	env.BNGetNumFriends = function() return 1 end
	env.BNGetFriendIndex = function() return 1 end
	BFL.GetBNetFriendInfo, env.C_BattleNet.GetAccountInfoByID = LiveAccount, LiveAccount
	env.C_BattleNet.GetFriendNumGameAccounts = function() return 1 end
	env.C_BattleNet.GetFriendGameAccountInfo = function()
		return { gameAccountID = matching.gameAccountID, playerGuid = matching.playerGuid, isOnline = true }
	end
	local model = BFL:GetModule("FriendsList")
	function model:GetReadableInviteField(record, key) return record and record[key] end
	function model:GetFriendUID(record) return record.uid end
	function model:GetInviteAccountEntries() return entries end
	function model:GetLiveMenuInviteAccount(entry)
		if not allowed then return nil, "Different ruleset" end
		return entry.gameAccountID and entry
	end
	function model:BuildAccountDisplay(entry) return entry end
	function model:IsOnlyOnlineMenuInviteAccount(identity, gameID)
		return onlyOnline and identity.id == 42 and gameID == 5
	end
	function model:SetLastInvitedAccountID(_, id) lastAccount = id end
	env.GetFriendsList = function() return model end

	local function menuElement(text, callback)
		local value = { text = text, callback = callback, enabled = true, children = {} }
		function value:CreateButton(label, handler)
			local entry = menuElement(label, handler)
			self.children[#self.children + 1] = entry
			return entry
		end
		function value:CreateDivider() end
		function value:QueueDivider() end
		function value:QueueTitle() end
		function value:CreateTitle(label) return self:CreateButton(label) end
		function value:SetResponder(handler) self.callback = handler end
		function value:SetCanSelect(predicate) self.canSelect = predicate end
		function value:SetEnabled(enabled) self.enabled = enabled end
		function value:SetTooltip(tooltip) self.tooltip = tooltip end
		function value:EnumerateElementDescriptions() return ipairs(self.children) end
		return value
	end
	local function count(root, label)
		local matches, first = 0, nil
		for _, item in ipairs(root.children) do
			if item.text == label then
				matches = matches + 1
				first = first or item
			end
		end
		return matches, first
	end

	execute(read(repo, "Modules/MenuBridge.lua"), "Modules/MenuBridge.lua")
	local bridge = BFL:GetModule("MenuBridge")
	BFL.HasSecretValues = true
	bridge._testCompanionAddOnLoaded = true
	local nativeTag = "MENU_UNIT_BN_FRIEND"
	local function NativeAddon(_, root) root:CreateButton("Third-party action") end
	local function CustomNames(_, root, context)
		if context.battleTag == "Tag#1234" then root:CreateButton("CustomNames") end
	end
	bridge:RegisterDynamicModifier(nativeTag, NativeAddon, "NativeAddon")
	bridge:RegisterDynamicModifier(nativeTag, CustomNames, "CustomNames")
	local function provider(addonName, label)
		check(bridge:RegisterProvider({
			addonName = addonName, menuTypes = { "BN_FRIEND", "BN_FRIEND_OFFLINE" }, fallbackIfDynamicModifier = true,
			populate = function(_, root, context)
				equal(context.bnetIDAccount, 42, "bridge receives the readable friend identity")
				root:CreateButton(label)
			end,
		}), "bridge provider registers")
	end
	provider("NativeAddon", "Duplicate fallback")
	provider("ProviderOnly", "Explicit provider")
	local populate = execute(
		between(legacy, "local function BFL_GetDisplayedInviteTypeSafe(", "\n-- Multi-Game-Account:")
		.. between(legacy, "local function BFL_FindBNetFriendData(", "local function BFL_GetBNetAccountInfo(")
		.. between(legacy, "function BFL:OpenBetterFriendlistContextMenu(", "local function BFL_CreateFriendMenuContext(")
		.. between(legacy, "local function BFL_CreateFriendMenuContext(", "\nBFL.NativeMenuActions = ")
		.. "\nreturn BFL_AddNativeFriendMenu", "native menu extension")

	local nativeWhisper, nativeInvite = function() end, function() end
	local row = {}
	local function makeMenu(omitInvite, disabled, nativeID)
		local menu = menuElement("root")
		local whisper = menu:CreateButton("Whisper", nativeWhisper)
		local favorite = menu:CreateButton("Add Favorite")
		local invite = not omitInvite and menu:CreateButton("Invite", nativeInvite)
		if disabled then invite:SetEnabled(false) end
		menu:CreateButton("Report")
		NativeAddon(row, menu)
		populate(menu, nativeTag, row, friend, true, { accountInfo = { gameAccountInfo = { gameAccountID = nativeID } } })
		check(whisper.callback == nativeWhisper, "Blizzard Whisper's responder stays intact")
		check(whisper.canSelect(), "the native Whisper responder can select the verified contact")
		liveTag = "Reused#1234"
		check(not whisper.canSelect(), "the original native menu cannot whisper to a replacement account")
		check(not favorite.canSelect(), "the original native menu cannot favorite a replacement account")
		liveTag = friend.battleTag
		if invite then
			check(invite.callback == nativeInvite, "Blizzard Invite's responder stays intact")
			if nativeID == matching.gameAccountID then
				check(invite.canSelect(), "the native Invite responder can select the authorized game account")
				liveTag = "Reused#1234"
				check(not invite.canSelect(), "the original native Invite cannot target a replacement account")
				liveTag = friend.battleTag
			end
			equal(invite.enabled, not disabled, "Blizzard Invite's enabled state stays intact")
			equal(#invite.children, 0, "Blizzard Invite remains a standalone action")
		end
		equal(count(menu, "Report"), 1, "existing standard action is not duplicated")
		equal(count(menu, "Note"), 1, "missing list-only action is restored")
		equal(count(menu, "BetterFriendlist"), 1, "BFL feature section appears once")
		equal(count(menu, "Third-party action"), 1, "captured modifier is not replayed in a native menu")
		equal(count(menu, "Duplicate fallback"), 0, "native registrations suppress the same addon's fallback")
		equal(count(menu, "Explicit provider"), 1, "provider-only actions work in the native menu")
		return menu, invite
	end
	local menu = makeMenu(false, true)
	equal(count(menu, "Invite"), 1, "a ruleset block preserves one native Invite")
	local _, picker = count(menu, "Invite Character")
	equal(picker.children[1].enabled, false, "the BFL action is disabled for the wrong ruleset")
	check(type(picker.children[1].tooltip) == "function", "the disabled BFL action carries a restriction tooltip")
	picker.children[1].callback()
	equal(#calls, 0, "even direct dispatch cannot send a mismatched invite")

	entries = {}
	menu = makeMenu()
	equal(count(menu, "Invite Character"), 0, "an empty cache cannot replace a usable native entry")
	friend.battleTag = "Tag#1234"
	equal(count(makeMenu(), "CustomNames"), 1, "the native link menu restores CustomNames from the verified BattleTag")
	local titleMenu = menuElement("root")
	CustomNames(row, titleMenu, { battleTag = friend.battleTag })
	populate(titleMenu, nativeTag, row, friend, true, { battleTag = friend.battleTag })
	equal(count(titleMenu, "CustomNames"), 1, "a native CustomNames submenu with its own BattleTag is never duplicated")
	local restrictedMenu = menuElement("root")
	local previousRestrictionCheck = BFL.IsActionRestricted
	BFL.IsActionRestricted = function() return inCombat end
	inCombat = true
	populate(restrictedMenu, nativeTag, row, friend, true, {})
	equal(count(restrictedMenu, "CustomNames"), 0, "CustomNames replay respects the bridge restriction in combat")
	inCombat = false
	BFL.IsActionRestricted = previousRestrictionCheck
	bridge._testCompanionAddOnLoaded = false
	local optOutMenu = menuElement("root")
	populate(optOutMenu, nativeTag, row, friend, true, {})
	equal(count(optOutMenu, "CustomNames"), 0, "the native menu honors the Menu Bridge opt-out")
	bridge._testCompanionAddOnLoaded = true
	entries = { matching, blocked }
	menu = makeMenu()
	_, picker = count(menu, "Invite Character")
	equal(#picker.children, 2, "the BFL picker contains both characters")
	check(picker.children[1].enabled and not picker.children[2].enabled, "only the matching account can be invited")
	allowed = false
	picker.children[1].callback()
	equal(#calls, 0, "a changed ruleset is rechecked at click time")
	equal(failure, "Different ruleset", "a newly blocked request shows the reason")
	allowed = true
	inCombat = true
	picker.children[1].callback()
	equal(#calls, 0, "the BFL callback stops in combat")
	inCombat, targetInParty = false, true
	picker.children[1].callback()
	equal(#calls, 0, "the BFL callback stops for a member of the player's group")
	targetInParty, targetAcceptsRequest = false, false
	picker.children[1].callback()
	equal(#calls, 0, "a Request to Join cannot turn into a direct invite before click")
	targetAcceptsRequest = true
	picker.children[1].callback()
	equal(calls[1][1], "request", "the matching account uses the direct request API")
	equal(lastAccount, 5, "a successful request preserves the last-account preference")

	entries = { matching }
	do
		local _, native = makeMenu(false, false, matching.gameAccountID)
		local _, fallback = count(makeMenu(true), "Request to Join")
		local originalCount, originalRead = env.BNGetNumFriends, BFL.GetBNetFriendInfo
		env.BNGetNumFriends = function() return 2 end
		BFL.GetBNetFriendInfo = function(index)
			if index == 2 then return LiveAccount() end
			return { bnetAccountID = 43, battleTag = "Other#1234", isFriend = true }
		end
		check(native.canSelect(), "Native Invite can follow the same friend to a new index")
		local before = #calls
		fallback.callback()
		equal(#calls, before + 1, "The fallback menu sends exactly one request after reordering")
		equal(calls[#calls][2], matching.gameAccountID, "Reordering keeps the selected game account")
		table.remove(calls)
		liveTag = "Replacement#1234"
		check(not native.canSelect(), "The scan cannot accept another BattleTag with the same account ID")
		fallback.callback()
		equal(#calls, before, "The fallback cannot invite a replacement")
		liveTag = friend.battleTag
		env.BNGetNumFriends, BFL.GetBNetFriendInfo = originalCount, originalRead
	end
	menu = makeMenu(false, true, 5)
	equal(count(menu, "Invite Character"), 0, "an existing disabled action for the same target is not duplicated")
	menu = makeMenu(false, true, 6)
	equal(count(menu, "Invite Character"), 1, "BFL can offer the compatible character instead of the native target")
	menu = makeMenu(true)
	equal(count(menu, "Request to Join"), 1, "a missing native action is appended once with the right label")
	entries, friend.gameAccountInfo = {}, matching
	menu = makeMenu(true)
	equal(count(menu, "Request to Join"), 1, "a readable primary account recovers a missing native action and empty cache")
	friend.gameAccountInfo = nil
	entries = { { text = "Match", gameAccountID = 5, isInvitable = true } }
	local wasForever = BFL.IsForever
	BFL.IsForever = true
	menu = makeMenu(true)
	local _, direct = count(menu, "Invite")
	equal(direct.enabled, false, "Forever requires a readable character GUID")
	BFL.IsForever = false
	menu = makeMenu(true)
	_, direct = count(menu, "Invite")
	equal(direct.enabled, true, "Retail offers a direct invite for one account without a GUID")
	onlyOnline = false
	direct.callback()
	equal(#calls, 1, "a second account appearing after menu open prevents a GUID-less invite")
	onlyOnline = true
	direct.callback()
	equal(calls[2][1], "invite", "the unambiguous Retail account uses the direct invite API")
	BFL.IsForever = wasForever

	local beforeGamepadInvite = #calls
	local choices
	local function choose(items) choices = items end
	entries = { matching }
	check(not BFL:CanInviteGamepadFriend(friend), "A join request does not advertise the controller's invitation")
	BFL:InviteGamepadFriend(friend, choose)
	equal(#calls, beforeGamepadInvite, "Y does not turn a join request into a group invitation")
	targetAcceptsRequest = false
	check(BFL:CanInviteGamepadFriend(friend), "An eligible account advertises the controller's invitation")
	BFL:InviteGamepadFriend(friend, choose)
	equal(calls[#calls][2], matching.gameAccountID, "Y invites the exact eligible game account directly")
	local alternative = { text = "Another character", playerGuid = "other-guid", gameAccountID = 7, isInvitable = true }
	entries = { matching, alternative }
	env.C_BattleNet.GetFriendNumGameAccounts = function() return 2 end
	env.C_BattleNet.GetFriendGameAccountInfo = function(_, index)
		local entry = entries[index]
		if entry then return { gameAccountID = entry.gameAccountID, playerGuid = entry.playerGuid, isOnline = true } end
	end
	BFL:InviteGamepadFriend(friend, choose)
	equal(#choices, 3, "Two eligible characters require an explicit choice")
	equal(#calls, beforeGamepadInvite + 1, "Displaying the choices does not send an invitation")
	allowed = false
	choices[3].func()
	equal(#calls, beforeGamepadInvite + 1, "Y rechecks the chosen account before inviting")
	allowed = true
	liveTag = "Reused#1234"
	choices[3].func()
	equal(#calls, beforeGamepadInvite + 1, "The controller picker rejects a replacement contact at the same account ID")
	liveTag = friend.battleTag
	choices[3].func()
	equal(calls[#calls][2], alternative.gameAccountID, "The character picker invites the chosen account")
	targetAcceptsRequest = true
	entries = { matching }
	menu = menuElement("root")
	bridge:PopulateMenu(row, menu, { bnetIDAccount = 42 }, "BN_FRIEND")
	equal(count(menu, "Third-party action"), 1, "BFL-owned menus still replay captured registrations")
	for _, helper in ipairs({ "BFL_AddPopoutChatButton", "BFL_AddDeleteCommunityMessageButton" }) do
		env[helper] = function() end
	end
	env.BFL_BuildCopyNameHandler = function() return function() end end
	local fallback
	local originalCreateContextMenu = BFL.CreateContextMenu
	BFL.CreateContextMenu = function(owner, generate)
		fallback = menuElement("root")
		generate(owner, fallback)
	end
	BFL:OpenFriendMenuFallback(row, friend)
	equal(count(fallback, "Whisper"), 1, "the fallback restores Whisper")
	equal(count(fallback, "Note"), 1, "the fallback keeps friend list actions")
	equal(count(fallback, "BetterFriendlist"), 1, "the fallback keeps BFL's group section")
	equal(count(fallback, "Third-party action"), 1, "the fallback replays a captured Menu Bridge action once")
	equal(count(fallback, "Duplicate fallback"), 0, "the fallback avoids a duplicate provider action")
	row.bflGroupActionUID, row.bflGroupActionKey = friend.uid, "bnet_title_ABCD2345"
	BFL:OpenFriendMenuFallback(row, friend)
	equal(groupActionKey, row.bflGroupActionKey, "the context menu carries the displayed row's group link")
	row.bflGroupActionUID, row.bflGroupActionKey = nil, nil
	local oldActive = BFL.StreamerMode.IsActive
	local oldMenuLabel = BFL.StreamerMode.GetFriendMenuLabel
	BFL.StreamerMode.IsActive = function() return false end
	BFL.StreamerMode.GetFriendMenuLabel = function(_, contact) if contact == friend then return "5247" end end
	BFL:OpenFriendMenuFallback(row, friend)
	equal(fallback.children[1].text, "5247", "Native privacy also masks the fallback menu title")
	BFL.StreamerMode.GetFriendMenuLabel = oldMenuLabel
	BFL.StreamerMode.IsActive = function() return true end
	local oldDB = BFL:GetModule("DB")
	BFL:RegisterModule("DB", { Get = function(_, key, default)
		if key == "streamerModeNameFormat" then return "nickname" end
		return default
	end, GetNickname = function() return "" end, GetTitleFriendGroupActionKey = function() end })
	friend.friendLevel = env.Enum.BattleNetFriendLevel.RealID
	friend.battleTag = "Masked#1234"
	BFL:OpenFriendMenuFallback(row, friend)
	equal(fallback.children[1].text, "Masked", "the fallback menu uses the short BattleTag when a Real ID friend has no nickname")
	friend.battleTag, friend.characterName = nil, "Character"
	BFL:OpenFriendMenuFallback(row, friend)
	equal(fallback.children[1].text, "Character", "the fallback menu uses the character when the tag is unavailable")
	friend.characterName = nil
	BFL:OpenFriendMenuFallback(row, friend)
	equal(fallback.children[1].text, BFL.L.UNKNOWN, "the fallback menu keeps Real ID private with no tag or character")
	BFL.modules.DB = oldDB
	BFL.StreamerMode.IsActive = oldActive
	BFL.CreateContextMenu = originalCreateContextMenu

	env._G = env
	local profileTarget, showProfile = nil, true
	env.TRP3_API = {
		configuration = { getValue = function(key) return key == "UnitPopups_ShowOpenProfile" and showProfile end },
		loc = { UNIT_POPUPS_OPEN_PROFILE = "Open RP profile" },
		slash = { openProfile = function(name) profileTarget = name end },
	}
	execute(read(repo, "Modules/Compat_TotalRP3.lua"), "Modules/Compat_TotalRP3.lua")
	BFL:GetModule("Compat_TotalRP3"):Initialize()
	local profileLabel, profileContext = "Open RP profile", { name = "Example-Realm" }
	bridge._testCompanionAddOnLoaded = false
	check(not bridge:IsEnabled(), "the capture bridge still requires the companion")
	menu = menuElement("root")
	bridge:PopulateMenu(row, menu, profileContext, "FRIEND", "MENU_UNIT_FRIEND")
	equal(count(menu, profileLabel), 1, "TRP3 works without the companion on the native menu")
	menu.children[#menu.children].callback()
	equal(profileTarget, "Example-Realm", "the standalone entry opens the correct profile")
	menu = menuElement("root")
	menu:CreateButton(profileLabel)
	bridge:PopulateMenu(row, menu, profileContext, "FRIEND", "MENU_UNIT_FRIEND")
	equal(count(menu, profileLabel), 1, "a native TRP3 action already on the menu is not duplicated")
	bridge:RegisterDynamicModifier("MENU_UNIT_FRIEND", function() error("must not replay") end, "totalRP3")
	menu = menuElement("root")
	bridge:PopulateMenu(row, menu, profileContext, "FRIEND", "MENU_UNIT_FRIEND")
	equal(count(menu, profileLabel), 0, "a native TRP3 registration that runs later suppresses the fallback")
	menu = menuElement("root")
	bridge:PopulateMenu(row, menu, profileContext, "FRIEND")
	equal(count(menu, profileLabel), 1, "an owned menu gets the fallback when captured callbacks are unavailable")
	showProfile = false
	menu = menuElement("root")
	bridge:PopulateMenu(row, menu, profileContext, "FRIEND")
	equal(count(menu, profileLabel), 0, "the standalone fallback still honors the TRP3 setting")

	bridge:RegisterDynamicModifier("MENU_UNIT_RECENT_ALLY", NativeAddon, "NativeAddon")
	menu = menuElement("root")
	bridge:PopulateMenu(row, menu, profileContext, "RECENT_ALLY")
	equal(count(menu, "Third-party action"), 0, "owned menus never replay callbacks without the companion")
	bridge._testCompanionAddOnLoaded = true
	bridge:PopulateMenu(row, menu, profileContext, "RECENT_ALLY")
	equal(count(menu, "Third-party action"), 1, "Recent Allies still uses the capture bridge with the companion")
end

do
	local original = "Old text [BFLG:0123456789abcdef]"
	local account = { note = original, bnetAccountID = 8 }
	local saved, target, errorMessage, box, titleEditor
	local notes = {
		FindBNetFriend = function(uid) if uid == "bnet_8" then return account end end,
		FindWoWFriend = function(name) if name == "Example-Realm" then return { guid = "Player-8-8" } end end,
		CreateBNetIdentity = function(record) return record end,
		IsReadableString = function(value) return type(value) == "string" end,
		SplitTitleGroupNote = function() return "Old text", "0123456789abcdef" end,
		AppendTitleGroupToken = function(text, token) return token and text .. " [BFLG:" .. token .. "]" or text end,
		CountNoteLetters = string.len,
		WriteBNetNote = function(uid, text, expected, _, identity)
			equal(uid, "bnet_8", "Note save keeps the selected account")
			equal(expected, original, "Note save requires the original note to still match")
			equal(identity, account, "Note save includes the original account identity")
			saved = text
			return false, "pending"
		end,
		WriteWoWNote = function(name, text, expected, _, identity)
			equal(name, "Example-Realm", "Character notes preserve realm identity")
			equal(expected, "", "An absent WoW note opens as an empty note")
			equal(identity, "Player-8-8", "Character note save uses the verified identity")
			saved = text
			return false, "changed"
		end,
	}
	local dialogs = {}
	local env = setmetatable({
		Dialogs = dialogs, StaticPopupDialogs = {},
		ERR_FRIEND_NOT_FOUND = "Save unavailable", SET_FRIENDNOTE_LABEL = "Note for %s",
		UIErrorsFrame = { AddExternalErrorMessage = function(_, message) errorMessage = message end },
		BFL = {
			FriendNotes = notes, IsActionRestricted = function() return false end,
			IsSecret = function() return false end, IsTitleFriend = function(record) return record.isTitle end,
			TitleFriendNotes = {
				IsEnabled = function() return true end,
				ManagesAccount = function(_, record) return record.isTitle end,
				ShowEditor = function(_, id, _, key, private)
					equal(key, "bnet_title_EXISTING", "The private editor retains the row's note identity")
					titleEditor = private and id
				end,
			},
		},
	}, { __index = _G })
	function dialogs:ShowInput(which, name, _, _, private)
		target = name
		box = {
			SetMaxLetters = function(edit, limit) edit.limit = limit end,
			SetText = function(edit, text) edit.text = text end,
			GetText = function(edit) return edit.text end,
		}
		check(private, "The gamepad note editor uses the tracked BFL dialog")
		self.spec = env.StaticPopupDialogs[which]
		self.spec.OnShow({ EditBox = box })
	end
	local editor = between(read(repo, "BetterFriendlist_Interactions/Modules/Dialogs.lua"), "function Dialogs:ShowGamepadFriendNote(", "-- Links and explicit copy actions")
	assert(load(editor, "@gamepad-note-editor", "t", env))()
	dialogs:ShowGamepadFriendNote("Friend", 8, "Friend", nil, "bnet_8")
	equal(target, "Friend", "The editor uses the selected friend's display name")
	equal(box.text, "Old text", "Group identity metadata stays out of the editor")
	equal(box.limit, 103, "The note editor reserves space for the existing group token")
	box.text = "New text"
	env.BFL.IsActionRestricted = function() return true end
	check(dialogs.spec.OnAccept({ EditBox = box }) and not saved and errorMessage and box.text == "New text",
		"Entering combat while editing a friend note keeps the draft open")
	env.BFL.IsActionRestricted = function() return false end
	errorMessage = nil
	check(not dialogs.spec.OnAccept({ EditBox = box }), "An accepted asynchronous write closes the dialog")
	equal(saved, "New text [BFLG:0123456789abcdef]", "Saving preserves the group token")
	dialogs:ShowGamepadFriendNote("Example-Realm", nil, "Character")
	equal(box.limit, 48, "Character notes use Blizzard's character note limit")
	box.text = "Draft"
	check(dialogs.spec.OnAccept({ EditBox = box }) and errorMessage and box.text == "Draft",
		"A concurrent note change keeps the draft open without overwriting the newer note")
	account.isTitle = true
	dialogs:ShowGamepadFriendNote("Friend", 8, "Friend", "bnet_title_EXISTING", "bnet_8")
	equal(titleEditor, 8, "Managed Title Friend notes use the existing title note store")

	-- Exercise the actual BattleTag key and save path. A numeric Title Friend
	-- stub alone cannot detect confusion between account IDs and note UIDs.
	local live = { bnetAccountID = 9, battleTag = "Example#9123", note = "Before", isFriend = true }
	env.BNGetNumFriends = function() return 1 end
	env.C_BattleNet = { GetFriendAccountInfo = function() return live end }
	env.BNSetFriendNote = function(id, value)
		equal(id, 9, "BattleTag note writes use the selected native ID")
		live.note = value
	end
	assert(load(read(repo, "Utils/FriendNotes.lua"), "@gamepad-friend-notes", "t", env))("BetterFriendlist", env.BFL)
	box, errorMessage = nil, nil
	local uid = env.BFL.FriendNotes.GetBNetUID(live)
	dialogs:ShowGamepadFriendNote("Example", 9, "Example", nil, uid)
	check(box and box.text == "Before" and not errorMessage, "A BattleTag friend opens by the verified note UID")
	box.text = "After"
	dialogs.spec.OnAccept({ EditBox = box })
	equal(live.note, "After", "The BattleTag note is saved")
	box = nil
	live.bnetAccountID = 10
	dialogs:ShowGamepadFriendNote("Example", 9, "Example", nil, uid)
	check(not box and errorMessage, "The verified UID cannot open a different account ID")
end

do
	local groupIDs = { "one", "two" }
	local matchingKey = "bnet_title_ORIGINAL"
	local DB = {
		GetFriendGroups = function() return groupIDs end,
		SetFriendGroups = function(_, uid, groups, _, key)
			equal(uid, "bnet_8", "Removing memberships retains the selected account")
			equal(groups, nil, "Removing all memberships clears them in one operation")
			if key ~= matchingKey then return false end
			groupIDs = {}
			return true
		end,
	}
	local groups = {
		GetAll = function()
			return {
				one = { id = "one", name = "Alpha", icon = 101, order = 1 },
				two = { id = "two", name = "Beta", icon = 102, order = 2 },
			}
		end,
		GetDisplayOrder = function(_, items) return { items.two, { builtin = true }, items.one } end,
	}
	local buttons = {}
	local choices = {}
	local menu = {
		CreateButton = function(_, text, action) buttons[text] = action end,
		CreateDivider = function() end,
		CreateCheckbox = function(_, text)
			local choice = { text = text }
			function choice:SetIconProfile(profile) self.icon = profile end
			table.insert(choices, choice)
			return choice
		end,
	}
	local groupEnv = setmetatable({
		L = { MENU_CREATE_GROUP = "Create", MENU_REMOVE_ALL_GROUPS = "Remove all" },
		BFL = {
			StyleSimpleMenuCheckbox = function(choice) choice.styled = true end,
			GetModule = function(_, name) if name == "DB" then return DB end end,
			ForceRefreshFriendsList = function() end,
		},
		GetGroups = function() return groups end,
	}, { __index = _G })
	local helper = between(read(repo, "BetterFriendlist_Interactions/Modules/NativeMenuActions.lua"), "local function BFL_AddGroupMembershipButtons(", "local function AddGroupsToFriendMenu(")
	local buildGroups = assert(load(helper .. "\nreturn BFL_AddGroupMembershipButtons", "@gamepad-group-memberships", "t", groupEnv))()
	buildGroups(menu, "bnet_8", true, matchingKey)
	equal(#choices, 2, "Only custom groups get checkboxes")
	equal(choices[1].text, "Beta", "Single friend groups use the same display order as multiple selections")
	check(choices[1].styled and choices[2].styled, "Single friend groups keep standard checkbox styling")
	check(not choices[1].icon and not choices[2].icon, "Single friend groups show names without group icons")
	groupIDs[3] = "added while open"
	matchingKey = "bnet_title_REPLACEMENT"
	buttons["Remove all"]()
	equal(#groupIDs, 3, "The controller group menu cannot clear memberships on a replacement friend")
	matchingKey = "bnet_title_ORIGINAL"
	buttons["Remove all"]()
	equal(#groupIDs, 0, "Remove all clears current group membership, including changes made with the menu open")
end

local updateRow = between(read(repo, "BetterFriendlist_DeferredViews/FriendsListRenderer.lua"), "function renderer.UpdateFriendButton(", "function renderer.UpdateInviteHeaderButton(")
check(updateRow:find("friendMenu:UpdateRow(self, button, friend)", 1, true), "native routing is installed by the shared friend row update")

-- A keyboard event reaches Blizzard only when the addon lets it propagate.
do
	local slots, afterKey, positionsUpdated = {}, nil, 0
	local inCombat, secure, nativeCloseBlocked = false, false, false
	env.InCombatLockdown = function() return inCombat end
	env.C_Timer = { After = function(_, callback) afterKey = callback end }
	env.GetUIPanel = function(slot) return slots[slot] end
	env.GetUIPanelAttribute = function() return "left" end
	env.HideUIPanel = function(frame, _, skipShownCheck)
		if not frame or (not frame.shown and not skipShownCheck) then return end
		check(not inCombat or secure, "Only Blizzard closes managed panels in combat")
		if nativeCloseBlocked and frame == env.BetterFriendsFrame then return end
		for slot, panel in pairs(slots) do
			if panel == frame then slots[slot] = nil end
		end
		frame.shown = false
	end
	env.securecall = function(name) return env[name]() end
	env.securecallfunction = function(callback)
		secure = true
		local handled = callback()
		secure = false
		return handled
	end
	env.CloseSpecialWindows = function() end
	env.UpdateUIPanelPositions = function() positionsUpdated = positionsUpdated + 1 end
	execute(read(forever, "Blizzard_GameMenuEsc/Blizzard_GameMenuEsc.lua"), "Forever Escape dispatch")
	local manager = read(forever, "Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua")
	execute(between(manager, "local function IsAnyWindowShown(", "function CloseAllWindows("), "Forever window close")
	env.RegisterGameMenuEscHandler(env.GameMenuEscPriority.AddOnPost, env.CloseWindows)

	local friends = { shown = false, attributes = {}, IsShown = function(self) return self.shown end }
	friends.EnableKeyboard = function() end
	friends.SetPropagateKeyboardInput = function(self, propagate)
		check(not inCombat, "Escape did not touch keyboard propagation in combat")
		self.propagate = propagate
	end
	friends.HookScript = function(self, name, callback) self[name] = callback end
	friends.IsProtected = function(self) return self.protected == true end
	friends.Hide = function(self)
		check(not inCombat or not self:IsProtected(), "The addon did not hide a protected frame in combat")
		self.shown = false
	end
	friends.Show = function(self)
		self.shown = true
		self:OnShow()
	end
	friends.GetAttribute = function(self, key) return self.attributes[key] end
	friends.SetAttribute = function(self, key, value)
		check(not inCombat, "The addon did not change panel attributes in combat")
		self.attributes[key] = value
	end
	env.BetterFriendsFrame = friends
	env.BetterFriendlistDB = { useUIPanelSystem = true }
	env.UIPanelWindows = {}
	env.ShowUIPanel = function(frame)
		check(not inCombat, "The addon did not call ShowUIPanel in combat")
		slots.left = frame
		env.UIPanelWindows.BetterFriendsFrame = {}
		frame:Show()
	end
	env._G = env
	BFL.IsMainline = true
	local core = read(repo, "Core.lua")
	execute(between(core, "local function RunNextFrame(", "function BFL.ResolveFriendsFrameRedirectTab("), "BFL Escape handler")
	local main = read(repo, "BetterFriendlist.lua")
	execute(between(main, "local function SuspendBetterFriendsFrameUIPanelForCombat()", "-- STORY MODE RAID TAB HANDLING")
		.. between(main, "function HideBetterFriendsFrame()", "-- Toggle the friends frame"), "BFL window lifecycle")
	env.GetFriendsList = function() end
	env.UpdateFriendsDisplay = function() end
	local modern = read(repo, "Modules/FriendsUI.lua")
	local social = {
		IsSectionAvailable = function() return true end,
		GetSectionForSocialTab = function(_, id) return id end,
		GetSelectedSection = function(self) return self.section end,
		SelectSection = function(self, id)
			self.section = id
			self.openingView = BFL.openingFriendsWindowView
			return id
		end,
	}
	env.FriendsUI = social
	execute(between(modern, "local SECTION_DEFINITIONS =", "local CONTACT_CHROME =")
		.. between(modern, "local function OpenSectionInWindow(", "function FriendsUI:OnTextScaleUpdated(")
		.. between(modern, "function FriendsUI:OpenSocialUISection(", "function FriendsUI:ToggleSocialUIReplacement("), "BFL Social controls")
	check(BFL:InstallLocalEscapeHandler(friends), "Forever installs the frame-local handler")
	local spellbook = { shown = true, IsShown = friends.IsShown }
	local groupFinder = { shown = true, IsShown = friends.IsShown }
	social:OpenSocialUISection("raid")
	check(slots.left == friends and social.section == "raid", "The Social controls open the requested section as a panel")
	check(social.openingView == "RaidFrame" and not BFL.openingFriendsWindowView,
		"The Social controls provide the target view for the opening transaction")
	slots.center, slots.right = spellbook, groupFinder
	friends:OnKeyDown("A")
	check(friends.shown and friends.propagate, "Ordinary keys still propagate")
	inCombat = true
	friends:OnKeyDown("ESCAPE")
	check(friends.shown and friends.propagate and not friends.BFL_LocalEscapeHidePending,
		"A managed panel leaves Escape to Blizzard during combat")
	if friends.propagate then env.ToggleGameMenu() end
	afterKey()
	check(not friends.shown and not spellbook.shown and not groupFinder.shown,
		"One Escape closes the managed friends list, spellbook and Group Finder")
	check(not next(slots) and positionsUpdated == 1, "Blizzard releases and recalculates the panel slots")

	social:ToggleSection("friends")
	check(friends.shown and not slots.left and social.section == "friends", "The Social toggle opens BFL outside the panel manager in combat")
	friends:OnKeyDown("ESCAPE")
	check(not friends.shown and friends.propagate and not friends.BFL_LocalEscapeHidePending,
		"An unprotected floating friends list closes immediately, even in combat")
	social:ToggleSection("friends")
	friends.protected = true
	friends:OnKeyDown("ESCAPE")
	check(friends.shown and friends.propagate and friends.BFL_LocalEscapeHidePending, "A protected window defers Escape until after combat")
	inCombat = false
	BFL:RestoreLocalEscapeHandlersAfterCombat()
	BFL:RestoreBetterFriendsFrameUIPanelAfterCombat()
	check(not friends.shown and friends.propagate, "Leaving combat finishes the protected window's close")
	friends.protected = false
	social:OpenSocialUISection("raid")
	check(slots.left == friends and social.section == "raid", "BFL can open as a panel again after combat")
	inCombat = true
	social:ToggleSection("raid")
	check(not friends.shown and slots.left == friends, "The Social toggle hides BFL without calling the panel manager in combat")
	inCombat = false
	BFL:RestoreBetterFriendsFrameUIPanelAfterCombat()
	check(not slots.left, "Leaving combat clears the stale native slot after a direct close")

	social:OpenSocialUISection("raid")
	inCombat, nativeCloseBlocked = true, true
	friends:OnKeyDown("ESCAPE")
	env.ToggleGameMenu()
	check(friends.shown, "Blizzard gets the first chance to close the panel")
	afterKey()
	check(not friends.shown and friends.propagate, "If the native close leaves unprotected BFL visible, the fallback closes it in combat")
	inCombat, nativeCloseBlocked = false, false
	BFL:RestoreBetterFriendsFrameUIPanelAfterCombat()
	check(not slots.left, "The combat fallback releases Blizzard's panel slot after combat")

	env.BetterFriendlistDB.useUIPanelSystem = false
	social:OpenSocialUISection("friends")
	check(friends.shown and not slots.left, "With hierarchy disabled, the Social controls open a floating window")
	spellbook.shown = true
	slots.center = spellbook
	friends:OnKeyDown("ESCAPE")
	check(not friends.shown and not friends.propagate and spellbook.shown, "Floating BFL retains its local Escape behavior")
	afterKey()
	check(friends.propagate, "The floating window restores propagation before its next show")

	local settings = {
		IsShown = friends.IsShown,
		IsProtected = friends.IsProtected,
		EnableKeyboard = friends.EnableKeyboard,
		SetPropagateKeyboardInput = friends.SetPropagateKeyboardInput,
		HookScript = friends.HookScript,
		Show = friends.Show,
		Hide = function(self)
			friends.Hide(self)
			self:OnHide()
		end,
	}
	env.BetterFriendlistSettingsFrame = settings
	local filterPreviewClears, filterEditorCloses = 0, 0
	env.Settings = {
		ClearFilterSortPreview = function() filterPreviewClears = filterPreviewClears + 1 end,
		HideFilterSortEditorPanel = function() filterEditorCloses = filterEditorCloses + 1 end,
	}
	local settingsSource = read(repo, "BetterFriendlist_Settings/Modules/SettingsPanel.lua")
	execute(between(settingsSource, "function Settings:OnLoad(frame)", "function Settings:RefreshVisibleWindowAnchor()"),
		"BFL Settings initialization")
	for _, path in ipairs({ "BetterFriendlist_Settings/BetterFriendlist_Settings.xml",
		"BetterFriendlist_Settings/BetterFriendlist_Settings_Classic.xml" }) do
		check(read(repo, path):find("BetterFriendlistSettings_OnLoad(self)", 1, true), path .. " passes its Settings frame on load")
	end
	env.Settings:OnLoad(settings)
	check(settings.BFL_LocalEscapeHandlerInstalled, "Settings installs its own Escape handler")
	settings:Show()
	settings:OnKeyDown("ESCAPE")
	check(settings.shown and settings.propagate, "Docked Settings lets the friends list handle Escape")
	settings.BFL_DockDisabled = true
	settings:OnKeyDown("W")
	check(settings.shown and settings.propagate, "Detached Settings propagates movement keys")
	settings:OnKeyDown("ESCAPE")
	check(not settings.shown and not settings.propagate, "Escape closes detached Settings with the friends list already hidden")
	check(filterPreviewClears == 1 and filterEditorCloses == 1, "Escape runs normal Settings cleanup")
	afterKey()
	settings:Show()
	inCombat = true
	settings:OnKeyDown("ESCAPE")
	check(not settings.shown and settings.propagate, "Unprotected detached Settings closes immediately in combat")
	settings:Show()
	settings.protected = true
	settings:OnKeyDown("ESCAPE")
	check(settings.shown and settings.BFL_LocalEscapeHidePending, "Protected detached Settings defers closing in combat")
	inCombat = false
	BFL:RestoreLocalEscapeHandlersAfterCombat()
	check(not settings.shown and settings.propagate, "A deferred Settings close completes after combat")
	settings:Show()
	inCombat = true
	settings:OnKeyDown("ESCAPE")
	settings.BFL_DockDisabled = false
	inCombat = false
	BFL:RestoreLocalEscapeHandlersAfterCombat()
	check(settings.shown and not settings.BFL_LocalEscapeHidePending, "Reattaching Settings cancels the deferred close")
end
io.write("[OK] Forever social actions smoke: " .. assertions .. " assertions, including native friend row routing\n")
