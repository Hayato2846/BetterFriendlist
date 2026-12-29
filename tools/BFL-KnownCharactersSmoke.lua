-- Lua 5.4: lua tools/BFL-KnownCharactersSmoke.lua <repo>
-- Complete production module, real menu/editor callbacks, settings and privacy
-- paths. Mocks cannot certify Blizzard's native taint/protected execution model.
local repo = assert(arg[1])
local function read(path)
	local file = assert(io.open(repo .. "/" .. path, "rb")); local value = file:read("*a"); file:close(); return (value:gsub("\r\n", "\n"))
end
local function between(source, first, last)
	local a = assert(source:find(first, 1, true), first)
	local b = assert(source:find(last, a + #first, true), last)
	return source:sub(a, b - 1)
end
local assertions = 0
local function check(value, message) assertions = assertions + 1; assert(value, message) end
local function equal(value, expected, message) check(value == expected, message .. ": " .. tostring(value)) end
local secret = setmetatable({}, { __index = function() error("Secret indexed") end,
	__pairs = function() error("Secret enumerated") end, __len = function() error("Secret measured") end,
	__concat = function() error("Secret concatenated") end, __tostring = function() error("Secret formatted") end })
local combat, streamer, preview, region, reads, creates = false, false, false, 3, 0, 0
local BFL = { L = {}, modules = {}, IsMainline = true }
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
function BFL:GetModule(name) return self.modules[name] end
function BFL:RegisterLocale() end
function BFL:IsSecret(value) return rawequal(value, secret) end
BFL.DebugPrint = function() end
BFL.StreamerMode = { IsActive = function() return streamer end }
BFL.modules.PreviewMode = { IsComponentEnabled = function() return preview end }
local callbacks = {}
function BFL:RegisterEventCallback(event, callback) callbacks[event] = callback end
local env = setmetatable({ BFL = BFL, BFL_LOCALE_ENUS = BFL.L, BetterFriendlistDB = {}, WOW_PROJECT_ID = 1,
	GetCurrentRegion = function() reads = reads + 1; return region end,
	GetServerTime = function() reads = reads + 1; return 1700000000 end,
	InCombatLockdown = function() return combat end, date = os.date, CANCEL = "Cancel",
	C_PartyInfo = setmetatable({}, { __index = function() error("Protected social action requested") end }),
}, { __index = _G })
env._G = env
local function execute(source, label) return assert(load(source, "@" .. label, "t", env))("BetterFriendlist", BFL) end
execute(read("Locales/enUS.lua"), "locales")
local known = execute(read("Modules/KnownCharacters.lua"), "KnownCharacters")
known:Initialize()
local friend = { type = "bnet", battleTag = "Ada#1234", bnetAccountID = 42 }
local function game(name, realm)
	return { characterName = name or "Ada", realmName = realm or "Home", isOnline = true,
		clientProgram = "WoW", wowProjectID = env.WOW_PROJECT_ID, regionID = region }
end
local account = { battleTag = "Ada#1234", bnetAccountID = 42, gameAccountInfo = game() }
check(not known:IsEnabled(), "Feature defaults off")
known:ObserveAccount(account)
check(not known:AddManual(friend, "Other-Home"), "Disabled features reject edits")
equal(known:GetTooltipLines(friend), nil, "Disabled features add no tooltip data")
equal(next(env.BetterFriendlistDB), nil, "Disabled features do not create private records")
equal(reads, 0, "Disabled features issue no metadata reads")
check(known:SetSetting("enabled", true), "Feature enables explicitly")
check(not known:AddManual(friend, "OnlyName"), "Unqualified names never guess a realm")
for _, name in ipairs({ secret, "Name|Hlink-Home", "Name\n-Home", "Name:Home", string.rep("x", 129) }) do
	check(not known:AddManual(friend, name), "Unreadable, encoded or oversized names are rejected")
end
check(known:AddManual(friend, "Manual-Black Rock"), "Manual realm-qualified identities are accepted")
check(known:AddManual(friend, "manual-BlackRock"), "Manual entries deduplicate canonical identities")
equal(#known:GetEntries(friend), 1, "Case/realm-space variants do not duplicate characters")
known:ObserveAccount(account)
equal(#known:GetEntries(friend), 1, "Automatic observation remains separately opt-in")
known:SetSetting("observeBattleNet", true)
known:ObserveAccount(account, { game("Other", "Home") })
equal(#known:GetEntries(friend), 2, "Independently indexed game-account rows are never treated as association proof")
known:ObserveAccount({ battleTag = "Ada#1234", gameAccountInfo = game("Other", "Home") })
equal(#known:GetEntries(friend), 3, "A later atomic primary snapshot adds another observed character")
local text = table.concat(known:GetTooltipLines(friend), "\n")
check(text:find("manual", 1, true) and text:find("last observed", 1, true), "Manual and dated observed sources remain distinct")
local nativeName = account.gameAccountInfo.characterName
equal(nativeName, "Ada", "Native game snapshots stay untouched")
known:AddManual(friend, "Ada-Home")
known:ObserveAccount(account)
local manualFound = false
for _, entry in ipairs(known:GetEntries(friend)) do if entry.name == "Ada-Home" then manualFound = entry.source == "manual" end end
check(manualFound, "Observation never overwrites an explicit manual source")
for _, invalid in ipairs({ secret, {}, { battleTag = secret, gameAccountInfo = game() },
	{ battleTag = "", bnetAccountID = 42, gameAccountInfo = game() },
	{ battleTag = "Ada#1234", gameAccountInfo = secret }, { _isMock = true, battleTag = "Ada#1234", gameAccountInfo = game("Fake") } }) do
	known:ObserveAccount(invalid)
end
equal(#known:GetEntries(friend), 3, "Secret snapshots and session-ID-only identities cannot authorize observation")
for _, field in ipairs({ "isOnline", "clientProgram", "characterName", "realmName", "regionID", "wowProjectID" }) do
	local bad = game("Hidden"); bad[field] = secret
	known:ObserveAccount({ battleTag = "Ada#1234", gameAccountInfo = bad })
end
local otherProject, otherRegion = game("WrongProject"), game("WrongRegion")
otherProject.wowProjectID, otherRegion.regionID = 2, 5
known:ObserveAccount(account, { otherProject, otherRegion })
equal(#known:GetEntries(friend), 3, "Secret and cross-region/project identities never enter current-client associations")
local hidden = game("HiddenOffline"); hidden.isAppearOffline = true
known:ObserveAccount({ battleTag = "Ada#1234", gameAccountInfo = hidden })
known:ObserveAccount({ battleTag = "Ada#1234", appearOffline = true, gameAccountInfo = game("HiddenAccount") })
known:ObserveAccount({ battleTag = "Ada#1234", isFriend = false, gameAccountInfo = game("RemovedFriend") })
equal(#known:GetEntries(friend), 3, "Appear-offline and explicitly non-friend snapshots are not observed")
local getTime, getRegion = env.GetServerTime, env.GetCurrentRegion
env.GetServerTime = function() return secret end
known:ObserveAccount({ battleTag = "Ada#1234", gameAccountInfo = game("SecretTime") })
env.GetServerTime = function() error("Unavailable clock") end
known:ObserveAccount({ battleTag = "Ada#1234", gameAccountInfo = game("ErrorTime") })
env.GetServerTime = getTime
env.GetCurrentRegion = function() return secret end
known:ObserveAccount(account)
equal(known:ResolveIdentity(friend), nil, "Secret region results never enter identity formatting")
env.GetCurrentRegion = getRegion
equal(#known:GetEntries(friend), 3, "Unusable time/region APIs cannot create an association")
local active = BFL.StreamerMode.IsActive
BFL.StreamerMode.IsActive = function() return secret end
equal(known:GetTooltipLines(friend), nil, "An unreadable privacy state fails closed")
BFL.StreamerMode.IsActive = function() error("Privacy unavailable") end
equal(known:GetTooltipLines(friend), nil, "Privacy API errors do not expose private characters")
BFL.StreamerMode.IsActive = active
for i = 1, 17 do check(known:AddManual(friend, "Alt" .. i .. "-Home"), "Manual entries fit within the bounded contact") end
check(not known:AddManual(friend, "Overflow-Home"), "Character storage is capped at 20")
equal(#known:GetEntries(friend), 20, "A full contact stays bounded")
known:SetSetting("maxTooltipCharacters", 3)
equal(#known:GetTooltipLines(friend), 5, "Tooltip has a title, three entries and a bounded remainder count")
known:SetSetting("maxTooltipCharacters", 100)
equal(#known:GetTooltipLines(friend), 12, "Tooltip limits clamp to ten")
check(not known:SetSetting("maxTooltipCharacters", secret) and not known:SetSetting("enabled", secret), "Secret settings never enter comparison or storage")
region = 5; equal(#known:GetEntries(friend), 0, "Regions have separate identity scopes"); region = 3
env.WOW_PROJECT_ID = 2; equal(#known:GetEntries(friend), 0, "Classic and Retail identities stay separate"); env.WOW_PROJECT_ID = 1
streamer = true
local previousReads = reads
known:ObserveAccount(account)
equal(#known:GetEntries(friend), 0, "Streamer Mode hides private associations")
check(not known:AddManual(friend, "Blocked-Home"), "Streamer Mode blocks edits")
equal(reads, previousReads, "Streamer Mode prevents new observations before metadata reads")
streamer, preview = false, true
known:ObserveAccount(account); equal(known:GetTooltipLines(friend), nil, "Preview data never becomes private observed history")
preview = false
combat = true
check(not known:AddManual(friend, "Combat-Home"), "No combat-time manual editor mutations")
check(not known:ConfirmClearAll(), "Combat never opens or queues an editor")
known:ObserveAccount(account)
check(known:GetTooltipLines(friend) ~= nil, "Read-only local tooltips remain usable in combat")
equal(creates, 0, "Combat needs no frame creation")
combat = false
known:Remove(friend, "Ada-Home")
known:ObserveAccount(account)
equal(#known:GetEntries(friend), 19, "Removing an observation blocks automatic re-addition")
known:ObserveAccount({battleTag = friend.battleTag, gameAccountInfo = game("FreshAlt")})
equal(#known:GetEntries(friend), 20, "Unlinking one character must still observe a different alt")
known:ClearContact(friend); known:ObserveAccount(account)
equal(next(known:GetStore(false).contacts), nil, "A suppression never takes up a contact slot")
equal(#known:GetEntries(friend), 0, "Forgetting a contact remains effective across native events")
known:ClearAll()
check(not known:GetStore(false).observeBattleNet, "Deleting all data revokes automatic-observation consent")
equal(next(known:GetStore(false).contacts), nil, "Deleting all data removes all links and tombstones")
known:SetSetting("observeBattleNet", true)
local hoveredFriend = { type = "bnet", battleTag = "Hover#1234", knownCharacterPrimary = game("Hovered"), gameAccountInfo = game("UnverifiedPreferred") }
check(known:GetTooltipLines(hoveredFriend) ~= nil, "Opted-in hovering can use the existing native snapshot immediately, without a refresh request")
local hoveredEntries = known:GetEntries(hoveredFriend)
equal(#hoveredEntries, 1, "A preferred-account selection cannot inject an extra observed identity")
equal(hoveredEntries[1].name, "Hovered-Home", "Hover observation uses only the captured atomic primary character")
known:ClearAll()

local main = { type = "wow", name = "Main-Home" }
local alt = { type = "wow", name = "Alt-Home" }
check(known:AddManual(main, "Alt-Home"), "WoW-only contacts support explicit links without Battle.net")
equal(#known:GetEntries(alt), 2, "An explicitly linked character can resolve its known group")
known:AddManual({ battleTag = "Other#5678" }, "Alt-Home")
equal(#known:GetEntries(alt), 0, "Ambiguous reverse matches never guess the owning contact")
known:ClearAll()
BFL.IsForever = true; env.WOW_PROJECT_ID = 18
BFL.AreRegionalUniqueNamesEnabled = function() return true end
check(known:AddManual({ type = "wow", name = "Ada-Lovelace" }, "Other Surname"), "Forever accepts regional full-name identities")
equal(#known:GetEntries({ type = "wow", name = "Ada Lovelace" }), 2, "Forever surname separators normalize without inventing a realm")
BFL.IsForever = false; env.WOW_PROJECT_ID = 1
BFL.AreRegionalUniqueNamesEnabled = function() return false end
known:ClearAll()

-- Real addon-owned editor/menu callbacks, with secure/native frame mutations forbidden.
local function widget()
	local object = { scripts = {}, shown = false, text = "" }
	for _, method in ipairs({ "SetSize", "SetWidth", "SetFrameStrata", "SetClampedToScreen", "SetJustifyH", "SetAutoFocus", "SetMaxLetters", "SetFocus", "ClearFocus" }) do object[method] = function() end end
	function object:SetPoint(_, relative) check(relative ~= env.FriendsTooltip, "Editor never anchors to a native/protected tooltip") end
	function object:SetText(value) self.text = value end
	function object:GetText() return self.text end
	function object:CreateFontString() return widget() end
	function object:SetScript(event, callback) self.scripts[event] = callback end
	function object:Show() self.shown = true end
	function object:Hide() self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
	function object:SetShown(value) self.shown = value end
	function object:SetAttribute() error("Protected attribute mutation") end
	return object
end
env.UIParent = {}
env.CreateFrame = function(kind, name, parent, template)
	check(not combat, "Editor creation stays outside combat")
	check(template ~= "SecureActionButtonTemplate", "Editor has no secure action template")
	creates = creates + 1
	local object = widget(); object.parent = parent
	if kind == "Frame" then equal(parent, env.UIParent, "Editor parent is independent UIParent"); object.TitleText, object.CloseButton = widget(), widget() end
	return object
end
check(known:AddManual(friend, "Editor-Home"), "Manual linking outside combat")
equal(#known:GetEntries(friend), 1, "Manual linking stores only local data")
local linked = { type = "wow", name = "Editor-Home" }
local linkedRoot = { CreateButton = function(self, _, callback) self.callback = callback end }
check(known:PopulateMenu(linkedRoot, linked), "A linked WoW character can manage the existing Battle.net group")
local editor = { Hide = function(self) self.session = nil end }
function editor:ShowContact(session) self.session = session end
BFL.modules.KnownCharacterEditor = editor
function BFL:GetWindow(key) return self.modules[key] end
BFL.OpenSimpleContextMenu = function() error("Friend entry must open the character editor directly") end
linkedRoot.callback()
check(editor.session and known:AddManual(editor.session.subject, "LinkedAgain-Home"), "Explicit link via reverse lookup")
equal(#known:GetEntries(friend), 2, "The editor preserves a stable BattleTag even when entered via a WoW reverse match")
known:ConfirmClearAll(); combat = true; callbacks.PLAYER_REGEN_DISABLED()
check(not known.dialog.shown, "Combat entry hides only the addon-owned editor")
combat = false
local root = { CreateButton = function(self, _, callback) self.callback = callback end }
check(known:PopulateMenu(root, friend), "Own friend menus expose known characters")
local menuBlock = between(read("BetterFriendlist_Interactions/Modules/NativeMenuActions.lua"), 'local KnownCharacters = BFL:GetModule("KnownCharacters")', 'local ContactMemory = BFL:GetModule("ContactMemory")')
env.hasBFLFriend, env.friendData = false, secret
env.rootDescription = setmetatable({}, { __index = function() error("Native/protected menu mutated") end })
execute(menuBlock, "Native menu exclusion")
env.hasBFLFriend = true
execute(menuBlock, "Opaque own-menu snapshot exclusion")
env.friendData, env.rootDescription = friend, root
root.callback = nil
execute(menuBlock, "Own-menu integration")
check(root.callback ~= nil, "The real BFL menu integration appends known characters only for own readable contexts")
root.callback()
check(editor.session and editor.session.owner == known:FindOwner(friend), "One click opens this contact")
streamer = true
editor:Hide()
root.callback()
check(not editor.session, "A stale menu cannot open private UI after Streamer Mode activates")
streamer = false
known:PopulateMenu(root, friend); root.callback()
check(editor.session, "An active editor is ready for privacy changes")
-- The actual StreamerMode entry point must scrub an already-open editor and
-- addon-owned tooltip text, not merely prevent future additions.
known:ConfirmClearAll()
env.FriendsTooltip = { KnownCharacterLines = { widget(), widget() } }
for _, line in ipairs(env.FriendsTooltip.KnownCharacterLines) do line:SetText("Private"); line:Show() end
env.StreamerMode = BFL.StreamerMode
local streamerSource = read("Modules/StreamerMode.lua")
local streamerStart = assert(streamerSource:find("function StreamerMode:UpdateState()", 1, true))
execute(streamerSource:sub(streamerStart), "Streamer privacy callback")
streamer = true; env.StreamerMode:UpdateState()
check(not known.dialog.shown, "Actual StreamerMode state changes close the editor")
check(not editor.session, "Streamer Mode scrubs the character editor")
for _, line in ipairs(env.FriendsTooltip.KnownCharacterLines) do check(not line.shown and line.text == "", "Actual StreamerMode state changes scrub visible addon-owned character lines") end
streamer = false
known:SetSetting("enabled", false)
check(known:ConfirmClearAll(), "Private data can be erased even with the feature disabled")
known.dialog.save.scripts.OnClick()
equal(next(known:GetStore(false).contacts), nil, "The real confirmation callback forgets all data")

known:SetSetting("maxTooltipCharacters", 3)
local legacy, frames, parent = {}, {}, {}
local function component(kind, host, config)
	equal(host, parent, "Legacy controls stay inside the addon-owned settings host")
	local control = config or {}; control.kind = kind
	legacy[#legacy + 1] = control
	return control
end
local components = {
	CreateSpacer = function(_, host) return component("spacer", host) end,
	CreateHeader = function(_, host, text) return component("header", host, { text = text }) end,
	CreateCheckbox = function(_, host, config) return component("toggle", host, config) end,
	CreateSlider = function(_, host, text, min, max, initial, formatter, callback)
		return component("slider", host, { label = text, min = min, max = max, initialValue = initial,
			formatter = formatter, callback = callback, SetStep = function(self, step) self.step = step end })
	end,
	CreateButton = function(_, host, text, callback, tooltip)
		return component("button", host, {
			label = text, callback = callback, tooltip = tooltip, width = 136,
			GetWidth = function(self) return self.width end,
			SetWidth = function(self, value) self.width = value end,
			GetFontString = function()
				return { GetStringWidth = function() return 180 end }
			end,
		})
	end,
}
local oldReads, oldCreates = reads, creates
known:RegisterLegacyControls(parent, components, frames)
equal(reads, oldReads, "Rendering legacy settings performs no native account/metadata reads")
equal(creates, oldCreates, "Registration uses existing settings components, never the manual editor")
equal(#frames, 6, "Legacy settings expose the complete section")
equal(legacy[2].text, BFL.L.KC_TITLE, "Legacy section has a localized title")
equal(legacy[3].initialValue, false, "Legacy master reflects opt-in state")
equal(legacy[4].initialValue, false, "Legacy observation remains independently opt-in")
equal(legacy[5].step, 1, "Legacy tooltip limits use integer steps")
equal(legacy[5].initialValue, 3, "Legacy tooltip limit starts at three")
equal(legacy[6].width, 204, "Legacy destructive action accommodates a long localized label")
local originalRefresh = BFL.ForceRefreshFriendsList
BFL.ForceRefreshFriendsList = function() error("Local settings must not trigger protected/layout refreshes") end
combat = true
legacy[3].callback(true); legacy[4].callback(true); legacy[5].callback(7)
check(known:IsEnabled(), "Legacy master callback enables local state even in combat")
equal(known:GetStore(false).maxTooltipCharacters, 7, "Legacy limit callback persists the requested integer")
equal(known:GetStore(false).observeBattleNet, true, "Legacy observation callback changes only explicit consent")
legacy[5].callback(secret)
equal(known:GetStore(false).maxTooltipCharacters, 7, "Legacy callbacks reject opaque settings values")
legacy[6].callback()
check(not known.dialog.shown, "Legacy erase confirmation cannot open in combat")
combat = false
legacy[6].callback(); known.dialog.save.scripts.OnClick()
equal(known:GetStore(false).observeBattleNet, false, "Legacy erase callback revokes automatic observation")
BFL.ForceRefreshFriendsList = originalRefresh
local legacyIntegration = between(read("BetterFriendlist_Settings/Modules/SettingsTabs.lua"), '\tlocal KnownCharacters = BFL:GetModule("KnownCharacters")\n', '\tFinishControlBuild(tab)')
env.tab, env.Components, env.allFrames = parent, components, {}
execute(legacyIntegration, "Legacy settings integration")
equal(#env.allFrames, 6, "The default settings tab actually registers the known-character section")
known:SetSetting("maxTooltipCharacters", 3)
known:SetSetting("observeBattleNet", true)
known:ObserveAccount(account)
known:ClearContact(friend)
local resumeRoot = { CreateButton = function(self, _, callback) self.callback = callback end }
known:PopulateMenu(resumeRoot, friend); resumeRoot.callback()
check(known:GetStore(false).suppressed[editor.session.owner] == true and known:Resume(editor.session.subject), "Resume a blocked contact even with no linked characters")
known:ObserveAccount(account)
equal(#known:GetEntries(friend), 1, "Only an explicit resume allows a forgotten contact to be observed again")
known:ClearAll()

-- Bounded cleanup of malformed/SavedVariables data before it becomes visible.
local store = known:GetStore(false)
store.contacts = { ["b:wow:1:3:ada#1234"] = { characters = {
	{ name = "Readable-Home", source = "manual" }, secret, { name = secret, source = "manual" },
	{ name = "Hidden-Home", source = secret }, { name = "HiddenTime-Home", source = "observed", lastSeen = secret },
} }, ["b:wow:1:3:not-a-stable-tag"] = { characters = {} } }
known.validatedStore = nil
equal(#known:GetEntries(friend), 1, "Malformed loaded sources, names and timestamps are dropped before tooltip use")
check(known:GetStore(false).contacts["b:wow:1:3:not-a-stable-tag"] == nil, "Loaded owner keys must contain a stable valid identity")
known:ClearAll()
store = known:GetStore(false)
for i = 1, 250 do
	local characters = {}
	for j = 1, 25 do characters["x" .. j] = { name = "Character" .. j .. "-Home", source = "manual" } end
	store.contacts["b:wow:1:3:tag" .. i .. "#1234"] = { characters = characters }
end
known.validatedStore = nil
store = known:GetStore(false)
local count = 0
for _, group in pairs(store.contacts) do
	count = count + 1
	local size = 0; for _ in pairs(group.characters) do size = size + 1 end
	check(size <= 20, "Loaded character collections are bounded")
end
check(count <= 200, "Loaded contacts are capped at 200")
known:ClearContact({ battleTag = "Unrecorded#9999" })
local afterCount = 0; for _ in pairs(store.contacts) do afterCount = afterCount + 1 end
check(afterCount <= 200, "Forgetting an unknown contact cannot create unbounded suppression tombstones")

-- Run complete production codec/database/export/import paths. Private graphs
-- must be excluded before copying or validation, even if a local graph cycles.
BFL.VERSION, BFL.Version = "3.0.1", "3.0.1"
BFL.UI = { CONSTANTS = { MAX_RECURSION_DEPTH = 10 } }
BFL.ForceRefreshFriendsList = function() end
BFL.GetNumWoWFriends = function() return 0 end
env.GetNormalizedRealmName = function() return "SmokeRealm" end
env.BNGetNumFriends = function() return 0 end
env.wipe = function(value) for key in pairs(value) do value[key] = nil end; return value end
env.CopyTable = function(value)
	if type(value) ~= "table" then return value end
	local result = {}; for key, child in pairs(value) do result[key] = env.CopyTable(child) end; return result
end
execute(read("BetterFriendlist_Settings/Utils/Encoding.lua"), "Encoding")
execute(read("BetterFriendlist_Settings/Utils/ProfileCodec.lua"), "ProfileCodec")
execute(read("Modules/Database.lua"), "Database")
execute(read("Modules/Groups.lua"), "Groups")
local settings = execute(read("Modules/Settings.lua"), "Settings")
execute(read("BetterFriendlist_Settings/Modules/ProfileTransfer.lua"), "ProfileTransfer")
BFL.modules.DB:Initialize()
env.BetterFriendlistDB.bnetUIDMigrationDone_v2 = true
env.BetterFriendlistDB.wowUIDMigrationDone_v1 = true
env.BetterFriendlistDB.wowUIDMigrationDone_v2 = true
env.BetterFriendlistDB.colorSnapshotMigrationDone = true
BFL.modules.Groups:Initialize()
local privateStore = env.BetterFriendlistDB.knownCharacters
privateStore.smokeCycle = privateStore
local codec, validated = BFL.ProfileCodec, false
local originalValidation = codec.ValidateData
codec.ValidateData = function(self, value)
	validated = true
	check(value.knownCharacters == nil, "Private data is excluded before graph validation or copying")
	return originalValidation(self, value)
end
local exported = assert(settings:ExportSettings())
codec.ValidateData = originalValidation
local serialized = assert(settings:DeserializeTable(assert(settings:DecodeString(exported))))
check(validated and serialized.knownCharacters == nil, "Exported profiles contain no private associations or collection preferences")
local foreign = { exportVersion = 3, customGroups = {}, friendGroups = {},
	knownCharacters = { enabled = true, observeBattleNet = true, contacts = { stolen = true } }, harmless = 7 }
local imported = settings:EncodeString(assert(settings:SerializeTable(foreign)))
check(settings:ImportSettings(imported), "A valid profile imports through the production staging transaction")
equal(env.BetterFriendlistDB.knownCharacters, privateStore, "Profile import preserves local private data instead of replacing it")
check(privateStore.observeBattleNet == false, "A foreign profile cannot silently grant observation consent")
check(privateStore.smokeCycle == privateStore, "Import preserves the original local graph without copying it")
privateStore.smokeCycle = nil
equal(env.BetterFriendlistDB.harmless, 7, "Normal profile imports remain functional")

-- Tooltip filtering must not delete associations or treat a cached/offline
-- character as the currently visible character.
streamer, preview, combat, region = false, false, false, 3
BFL.IsForever = false
env.WOW_PROJECT_ID = 1
BFL.AreRegionalUniqueNamesEnabled = function() return BFL.IsForever end
env.BetterFriendlistDB.knownCharacters = nil
known.validatedStore, known.validatedContacts = nil, nil
known:SetSetting("enabled", true)
local currentFriend = { type = "bnet", battleTag = "Current#1234", gameAccountInfo = game("Current", "Black Rock") }
check(known:AddManual(currentFriend, "Current-BlackRock"), "Current-character fixture is stored")
equal(known:GetTooltipLines(currentFriend), nil, "The current character alone adds no redundant tooltip section")
equal(#known:GetEntries(currentFriend), 1, "Tooltip filtering preserves the stored character")
currentFriend.gameAccountInfo.characterName = "CURRENT"
equal(known:GetTooltipLines(currentFriend), nil, "Current-character comparison normalizes case and realm spaces")
check(known:AddManual(currentFriend, "Alt-Home"), "A separate known character remains stored")
known:SetSetting("maxTooltipCharacters", 1)
local filtered = known:GetTooltipLines(currentFriend)
equal(#filtered, 2, "The current character consumes neither the visible limit nor the remainder count")
check(filtered[2]:find("Alt-Home", 1, true), "The remaining tooltip entry is the other character")
currentFriend.gameAccountInfo.realmName = "OtherRealm"
equal(#known:GetTooltipLines(currentFriend), 3, "An identically named character on another realm is not filtered")
currentFriend.gameAccountInfo.realmName = "Black Rock"
currentFriend.gameAccountInfo.isOnline = false
equal(#known:GetTooltipLines(currentFriend), 3, "Offline Battle.net friends retain their stored known characters")
currentFriend.gameAccountInfo.isOnline = true
for _, field in ipairs({ "isOnline", "clientProgram", "wowProjectID", "regionID", "characterName", "realmName" }) do
    local previous = currentFriend.gameAccountInfo[field]
    currentFriend.gameAccountInfo[field] = secret
    equal(#known:GetTooltipLines(currentFriend), 3, "Unreadable " .. field .. " cannot suppress a stored character")
    currentFriend.gameAccountInfo[field] = previous
end
currentFriend.gameAccountInfo.wowProjectID = 2
equal(#known:GetTooltipLines(currentFriend), 3, "A character in another WoW project cannot suppress a local identity")
currentFriend.gameAccountInfo.wowProjectID, currentFriend.gameAccountInfo.regionID = 1, 5
equal(#known:GetTooltipLines(currentFriend), 3, "A character in another region cannot suppress a local identity")
currentFriend.gameAccountInfo.regionID = 3
local wowFriend = { type = "wow", name = "Current-BlackRock" }
check(known:AddManual(wowFriend, "Other-Home"), "A WoW friend's known-character fixture is stored")
check(not table.concat(known:GetTooltipLines(wowFriend), "\n"):lower():find("current-blackrock", 1, true), "A WoW friend's visible name is not repeated in known characters")
BFL.IsForever = true
local foreverFriend = { type = "bnet", battleTag = "Forever#1234", gameAccountInfo = game("Ada Silver Moon", "IgnoredRealm") }
check(known:AddManual(foreverFriend, "Ada Silver Moon"), "Forever surname fixture is stored")
equal(known:GetTooltipLines(foreverFriend), nil, "Forever regional names exclude the current full surname without treating it as a realm")
-- Upgraded records retain confirmed metadata even when optional fields disappear.
BFL.IsForever, env.WOW_PROJECT_ID = false, 1
known:SetSetting("maxTooltipCharacters", 3)
known:SetSetting("observeBattleNet", true)
local history = { type = "bnet", battleTag = "History#1234", bnetAccountID = 57 }
check(known:AddManual(history, "Souvenir-BlackRock"), "Older manual links remain usable")
local stamp = 1000000
env.GetServerTime = function() return stamp end
local snapshot = game("Souvenir", "Black Rock")
snapshot.className, snapshot.raceName, snapshot.characterLevel = "Mage", "Human", 55
snapshot.factionName, snapshot.areaName = "Alliance", "City: Lower Ward"
known:ObserveAccount({ battleTag = history.battleTag, gameAccountInfo = snapshot })
equal(known:GetEntries(history)[1].source, "manual", "Observed metadata preserves manual provenance")
equal(known:GetEntries(history)[1].lastSeen, stamp, "Manual links record the actual later sighting")
for _, value in ipairs({ "Mage", "Human", "55", "Alliance", "City: Lower Ward" }) do
	check(table.concat(known:GetTooltipLines(history), "\n"):find(value, 1, true), "Tooltip shows " .. value)
end
local historyOwner = known:FindOwner(history)
local saved = known:GetStore(false).contacts[historyOwner].characters
local savedCharacter, searchVersion = saved["souvenir-blackrock"], BFL.KnownCharactersSearchVersion
stamp = stamp + 1
known:ObserveAccount({ battleTag = history.battleTag, gameAccountInfo = snapshot })
equal(saved["souvenir-blackrock"], savedCharacter, "An unchanged sighting reuses the saved entry")
equal(savedCharacter.lastSeen, stamp, "An unchanged sighting still advances lastSeen")
equal(BFL.KnownCharactersSearchVersion, searchVersion, "Updating lastSeen leaves the name search index valid")
stamp = stamp + 10
snapshot.className, snapshot.raceName, snapshot.characterLevel = "", secret, 56
snapshot.factionName, snapshot.areaName = nil, "|Kprotected|k"
known:ObserveAccount({ battleTag = history.battleTag, gameAccountInfo = snapshot })
local remembered = known:GetEntries(history)[1]
equal(remembered.className, "Mage", "A blank class does not erase the previous class")
equal(remembered.raceName, "Human", "An unreadable race does not erase a known race")
equal(remembered.zone, "City: Lower Ward", "A protected zone is excluded from storage")
equal(remembered.level, 56, "A readable level replaces an older sighting")
equal(remembered.lastSeen, stamp, "Latest sighting advances even when some details are absent")
stamp = stamp - 5
snapshot.characterLevel, snapshot.areaName = 50, "Stale zone"
known:ObserveAccount({ battleTag = history.battleTag, gameAccountInfo = snapshot })
equal(known:GetEntries(history)[1].level, 56, "A stale snapshot cannot overwrite newer metadata")

local function MakeTooltip()
	local id = {}
	return {
		AddLine = function() end,
		GetOwner = function() return id end,
		Hide = function(self) self.hidden = true end,
	}
end
local guildTip, brokerTip = MakeTooltip(), MakeTooltip()
check(known:AddTooltipLines(guildTip, { type = "wow", name = "Souvenir-BlackRock" }) == false,
	"The only linked character is suppressed when it is already the guild tooltip subject")
stamp = stamp + 20
snapshot.isOnline = false
local batch = { battleTag = history.battleTag, bnetAccountID = 57, gameAccountInfo = snapshot }
local secondary = game("Secondary")
local current, lookups = batch, 0
BFL.GetBNetFriendInfo = function(index)
	equal(index, 2, "Additional observations validate the exact friend index")
	lookups = lookups + 1
	return current
end
local complete = known:BeginIndexedObservation(batch, 2)
check(complete and complete({ secondary }), "Matching BattleTag and session ID prove the additional snapshot")
equal(lookups, 2, "The account identity is checked before and after the batch")
equal(known:GetEntries(history)[1].name, "Secondary-Home", "Stored sightings are ordered by recency with a deterministic tie break")
complete = known:BeginIndexedObservation(batch, 2)
current = { battleTag = batch.battleTag, bnetAccountID = 58, gameAccountInfo = snapshot }
check(complete and not complete({ game("WrongSeat") }), "A changed account ID invalidates all additional rows")
equal(#known:GetEntries(history), 2, "A rejected batch leaves the history unchanged")
current = batch
complete = known:BeginIndexedObservation(batch, 2)
current = { battleTag = "Other#9876", bnetAccountID = batch.bnetAccountID, gameAccountInfo = snapshot }
check(complete and not complete({ game("WrongContact") }), "A different BattleTag rejects a batch even when its session ID matches")
equal(known:BeginIndexedObservation(batch, 2), nil, "A reused index with a different tag fails before reading additional rows")
current = batch
complete = known:BeginIndexedObservation(batch, 2)
current = secret
check(complete and not complete({ game("Hidden") }), "An opaque identity cannot authorize a persisted association")
current = batch
complete = known:BeginIndexedObservation(batch, 2)
check(complete and complete({ secret, secondary }), "A matching batch skips protected game records and still observes readable rows")
equal(#known:GetEntries(history), 2, "Protected game data does not produce a history entry")
streamer = true
local before = lookups
equal(known:BeginIndexedObservation(batch, 2), nil, "Streamer Mode prevents additional reads")
equal(lookups, before, "Privacy gate runs before touching native lookups")
equal(known:GetSearchNames(history), nil, "Streamer Mode prevents alt search")
streamer = false

check(known:PopulateMenu(root, history), "The existing Known Characters menu provides main selection")
root.callback()
check(known:SetMain(editor.session.subject, "Souvenir-BlackRock"), "Main can be selected in this editor")
check(known:GetEntries(history)[1].isMain, "Main selection is stored and sorts first")
check(table.concat(known:GetTooltipLines(history), "\n"):find("(main)", 1, true), "Tooltips mark the selected main")
root.callback()
check(known:SetMain(editor.session.subject, nil), "Clear the selected main")
check(not known:GetEntries(history)[1].isMain, "Clear main returns to recency order")
check(not known:SetMain(history, "Unknown-Home"), "Cannot select an unlinked character")
combat = true
check(not known:SetMain(history, "Souvenir-BlackRock"), "Cannot change the main in combat")
combat = false
check(known:SetMain(history, "Souvenir-BlackRock"), "The main is selectable after combat")
BFL.modules.PreviewMode.IsComponentEnabled = function(_, component) return component == "guild" end
check(not known:AddGuildTooltipLines(guildTip, "Souvenir-BlackRock"), "Guild preview does not display saved associations")
BFL.modules.PreviewMode.IsComponentEnabled = function() return preview end
check(known:AddGuildTooltipLines(guildTip, "Souvenir-BlackRock"),
	"The uniquely associated guild member shows the other known character")
check(known:AddTooltipLines(brokerTip, history), "The broker can render the same known records")
streamer = true
known:HideSurfaces()
check(guildTip.hidden and brokerTip.hidden, "Privacy closes both visible detail tooltips")
streamer = false
known:Sanitize(known:GetStore(false))
check(known:GetEntries(history)[1].isMain and known:GetEntries(history)[1].raceName == "Human", "Saved main and metadata survive validation")
check(known:Remove(history, "Souvenir-BlackRock"), "The selected main can be unlinked")
equal(#known:GetEntries(history), 1, "Unlink removes only the requested character")
check(not known:GetEntries(history)[1].isMain, "Unlink clears the selected main")
check(not table.concat(known:GetSearchNames(history), "\n"):find("souvenir", 1, true), "Deleted links leave the search cache")
-- Exercise the real menus with native class/spec metadata, never unit inspection.
do
	known:ClearAll()
	BFL.IsForever, BFL.IsClassicEra, BFL.IsTBCClassic = false, false, false
	BFL.AreRegionalUniqueNamesEnabled = function() return false end
	env.LOCALIZED_CLASS_NAMES_MALE = { DRUID = "Druid", DEATHKNIGHT = "Death Knight", MONK = "Monk" }
	env.RAID_CLASS_COLORS = { DRUID = { r = 1, g = 0.5, b = 0 } }
	env.TANK, env.HEALER, env.DAMAGER = "Tank", "Healer", "Damage"
	env.C_Timer = { After = function(_, callback) callback() end }
	local calls, catalog = 0, {
		[6] = { { 250, "Blood", "TANK" }, { 252, "Unholy", "DAMAGER" } },
		[10] = { { 268, "Brewmaster", "TANK" } },
		[11] = { { 104, "Guardian", "TANK" }, { 105, "Restoration", "HEALER" } },
	}
	env.C_SpecializationInfo = { GetAllClassIDs = function() return { 6, 10, 11 } end,
		GetNumSpecializationsForClassID = function(id) calls = calls + 1; return #catalog[id] end }
	env.GetClassInfo = function(id)
		local token = BFL.ClassUtils:GetClassFileFromClassID(id)
		return env.LOCALIZED_CLASS_NAMES_MALE[token], token, id
	end
	env.GetSpecializationInfoForClassID = function(id, slot)
		local spec = catalog[id][slot]
		return spec[1], spec[2], nil, nil, spec[3], false, false -- boost eligibility is unrelated
	end
	execute(read("Utils/ClassUtils.lua"), "ClassUtils")
	execute(read("Modules/KnownCharacterSpecs.lua"), "KnownCharacterSpecs")
	local contact = { type = "bnet", battleTag = "Roles#123", connected = true, gameAccountInfo = game("Leaf", "Home") }
	check(known:AddManual(contact, "Rune-Home") and known:AddManual(contact, "Chi-Home"), "Three linked characters")
	equal(known:GetSpecSummary(contact), nil, "No guesses or specializations by default")
	equal(calls, 0, "Untouched characters load no specialization catalog")
	local session, entry
	local function open(name, class)
		check(known:PopulateMenu(root, contact), "Open the real known characters editor")
		root.callback()
		session = editor.session
		entry = known:GetStore(false).contacts[session.owner].characters[name:lower()]
		if class then
			for _, info in ipairs(known:GetClasses()) do
				if info.name == class then check(known:SetSpecClass(session, entry, info), "Set manual class") end
			end
		end
	end
	local function find(label)
		local captured, target = session, entry
		for _, option in ipairs(known:GetSpecChoices(known:GetSpecClass(entry))) do
			if option.label == label then
				return { func = function() known:ToggleSpec(captured, target, option) end,
					checked = function() return target.specs and target.specs[option.id] end, choice = option }
			end
		end
		error("Missing choice: " .. tostring(label))
	end
	local countSpecs = env.C_SpecializationInfo.GetNumSpecializationsForClassID
	env.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 0 end
	open("Leaf-Home", "Druid")
	check(#known:GetSpecChoices(known:GetSpecClass(entry)) == 0, "Temporarily missing metadata cannot produce orphaned role choices")
	env.C_SpecializationInfo.GetNumSpecializationsForClassID = countSpecs
	open("Leaf-Home")
	local guardian = find("Guardian")
	guardian.func(); find("Restoration").func()
	check(guardian.checked(), "Checkbox reflects the current selection")
	local summary = known:GetSpecSummary(contact)
	check(summary.charspecs:find("|cffff8000Guardian|r") and summary.charspecs:find("Restoration"), "Multi-select uses class colors")
	check(known:ToggleSpec(session, entry, find("Restoration").choice, true), "Preferred spec may be selected")
	check(known:GetSpecSummary(contact).charspecs:find("Restoration") < known:GetSpecSummary(contact).charspecs:find("Guardian"), "Preferred spec sorts first")
	local replacement = known:GetClasses()[1]
	check(not known:SetSpecClass(session, entry, replacement) and entry.preferredSpec == 105, "Unconfirmed class switch leaves selections intact")
	known:Sanitize(known:GetStore(false))
	open("Leaf-Home")
	equal(entry.preferredSpec, 105, "Preferred spec survives reloading")
	find("Restoration").func()
	equal(entry.preferredSpec, nil, "Unchecking the preferred spec removes the preference")
	find("Restoration").func()
	open("Rune-Home", "Death Knight")
	find("Blood").func(); find("Unholy").func()
	open("Chi-Home", "Monk")
	find("Brewmaster").func()
	summary = known:GetSpecSummary(contact)
	equal(summary.accountroles, "Tank, Healer, Damage", "Account roles are distinct and in stable order")
	check(summary.accountspecs:find("Blood") and summary.accountspecs:find("Brewmaster")
		and not summary.charspecs:find("Brewmaster"), "Character and account summaries are distinct")
	equal(calls, 3, "Only requested class catalogs are loaded once")
	local function tooltip() return table.concat(known:GetTooltipLines(contact), "\n") end
	check(tooltip():find("Guardian") and tooltip():find("Blood") and tooltip():find("Tank"), "Tooltip includes current and related characters")
	for _, tag in ipairs({ secret, "" }) do
		local unknown = { type = "bnet", battleTag = tag, bnetAccountID = 8888, connected = true, gameAccountInfo = game("Leaf", "Home") }
		equal(known:GetSpecSummary(unknown), nil, "An unidentified account cannot use a reverse name match")
		unknown.gameAccountInfo.regionID = 5
		equal(known:GetSpecSummary(unknown), nil, "An unrelated region cannot expose another account's roles")
		check(not known:PopulateMenu(root, unknown), "An unidentified account cannot edit another account's choices")
	end
	local original = contact.gameAccountInfo
	check(known:Put(known:FindOwner(contact), "Leaf-Home", "observed", 1795564800, { className = "Druid" }),
		"An observation can update class details independently of manual choices")
	equal(known:GetSpecSummary(contact).charspecs, summary.charspecs, "New sightings keep both manual picks")
	contact.gameAccountInfo = game("Rune", "Home")
	check(known:GetSpecSummary(contact).charspecs:find("Unholy"), "Switches to the displayed character")
	contact.gameAccountInfo.regionID = 5
	equal(known:GetSpecSummary(contact).charspecs, "", "No match across regions")
	contact.gameAccountInfo = original
	contact.connected = false
	equal(known:GetSpecSummary(contact).charspecs, "", "An offline Battle.net friend has no current spec")
	contact.connected = true
	for _, field in ipairs({ "knownCharacterAppearOffline", "knownCharacterIsFriend", "appearOffline", "isFriend" }) do
		for _, flag in ipairs({ field:lower():find("offline") ~= nil, secret }) do
			contact[field] = flag
			equal(known:GetSpecSummary(contact).charspecs, "", "Hidden or private " .. field .. " is never the current character")
			local entries = known:GetTooltipEntries(contact)
			equal(#entries, 3, "Private presence keeps all three locally stored characters in history")
		end
		contact[field] = nil
	end
	original.isAppearOffline = true
	equal(known:GetSpecSummary(contact).charspecs, "", "Hidden game account does not identify a current character")
	original.isAppearOffline = nil
	known:Sanitize(known:GetStore(false))
	equal(known:GetSpecSummary(contact).accountspecs, summary.accountspecs, "Survives load-time validation")
	local change, cancel
	BFL.ShowColorPicker = function(_, _, _, _, set, reset) change, cancel = set, reset end
	open("Leaf-Home")
	known:PickSpecColor(known:GetSpecClass(entry), find("Guardian").choice)
	change(0, 1, 0)
	check(known:GetSpecSummary(contact).charspecs:find("|cff00ff00Guardian|r"), "Custom spec color")
	cancel()
	equal(known:GetSpecSummary(contact).charspecs, summary.charspecs, "Cancel restores class color")
	open("Leaf-Home")
	guardian = find("Guardian")
	combat = true; guardian.func(); combat = false
	streamer = true; guardian.func()
	equal(known:GetSpecSummary(contact), nil, "Private mode hides local selections")
	streamer, preview = false, true
	equal(known:GetSpecSummary(contact), nil, "Settings previews never read private choices")
	preview = false
	equal(known:GetSpecSummary(contact).charspecs, summary.charspecs, "Stale and blocked writes do nothing")
	known:Remove(contact, "Leaf-Home"); known:AddManual(contact, "Leaf-Home")
	guardian.func()
	equal(known:GetSpecSummary(contact).charspecs, "", "Re-linking never revives or inherits stale specs")
	open("Rune-Home")
	find("Blood").func(); find("Unholy").func()
	equal(known:GetSpecSummary(contact).accountspecs:find("Blood"), nil, "All specializations may be unchecked")
	known:ClearAll()
	BFL.IsClassicEra = true
	check(known:AddManual(contact, "Leaf-Home"), "Link on a client with talent trees")
	open("Leaf-Home")
	find("Tank").func(); find("Healer").func()
	equal(known:GetSpecSummary(contact).accountroles, "Tank, Healer", "Classic manual roles")
	check(tooltip():find("Healer"), "A lone current character still has a useful tooltip")
	BFL.IsClassicEra, BFL.IsTBCClassic = false, true
	equal(known:GetSpecSummary(contact).accountroles, "Tank, Healer", "Anniversary uses explicit roles even if shared APIs exist")
	known:ClearContact(contact)
	equal(known:GetSpecSummary(contact), nil, "Forgetting a contact forgets all role choices")
	-- Drive the lazy Tools window using production actions and a minimal frame mock.
	BFL.IsTBCClassic = false
	local noop = function() end
	local created = 0
	local function region()
		created = created + 1
		local obj = { scripts = {}, visible = true }
		function obj:SetScript(key, fn) self.scripts[key] = fn end
		function obj:Show() self.visible = true end
		function obj:Hide()
			if self.visible and self.scripts.OnHide then self.scripts.OnHide(self) end
			self.visible = false
		end
		function obj:SetShown(show) self.visible = show end
		function obj:IsShown() return self.visible end
		function obj:SetText(text) self.text = text end
		function obj:GetText() return self.text end
		function obj:GetHeight() return self.height or 340 end
		function obj:GetWidth() return self.width or 800 end
		function obj:SetSize(w, h) self.width, self.height = w, h end
		function obj:SetVerticalScroll(offset) self.offset = offset end
		function obj:GetVerticalScroll() return self.offset or 0 end
		function obj:GetFrameLevel() return 1 end
		function obj:SetTexture(texture) self.texture = texture end
		function obj:SetChecked(checked) self.checked = checked end
		function obj:Click() self.scripts.OnClick(self) end
		obj.HookScript, obj.CreateTexture, obj.CreateFontString = obj.SetScript, region, region
		for method in ("SetPoint SetWidth SetHeight SetWordWrap SetJustifyH SetColorTexture SetAllPoints SetTextColor " ..
			"SetTexCoord SetHighlightTexture SetAlpha SetDesaturated SetFrameStrata SetNormalFontObject SetHighlightFontObject SetToplevel SetMovable EnableMouse " ..
			"EnableMouseWheel SetClampedToScreen RegisterForDrag StartMoving StopMovingOrSizing SetScrollChild SetFrameLevel " ..
			"SetMaxLetters SetAutoFocus ClearFocus SetFocus SetScale ClearAllPoints Raise"):gmatch("%S+") do obj[method] = noop end
		return obj
	end
	env.UIParent, env.CreateFrame = region(), region
	env.GameTooltip = { GetOwner = noop }
	BFL.modules.Settings = { CreateSettingsScrollFrame = region }
	BFL.modules.LegacySettingsStyle = { CreateRule = region, GetWindowStyle = noop, SkinActions = noop,
		RefreshWindowBackground = noop, SkinAuxiliaryWindow = noop }
	BFL.SettingsComponents = {
		CreateButton = function(_, _, label, fn)
			local button = region(); button:SetScript("OnClick", fn); button:SetText(label); return button
		end,
		CreateDropdown = function(_, _, _, _, _, fn)
			local holder = region(); holder.DropDown = region(); holder.choose = fn; return holder
		end,
	}
	BFL.SetDropdownText = function(obj, text) obj:SetText(text) end
	BFL.SetRoleIconTexture = function(tex, role) tex:SetTexture(role) end
	BFL.GetRoleIconMarkup = function() return "" end
	execute(read("BetterFriendlist_Tools/Modules/KnownCharacterEditor.lua"), "KnownCharacterEditor")
	editor = BFL:GetModule("KnownCharacterEditor")
	check(not editor.frame, "Tools load creates no character window")
	known:ClearAll()
	contact.displayName = "Private Name"
	BFL.StreamerMode.ShouldMaskFriend = function() return true end
	known:PopulateMenu(root, contact); root.callback()
	local frame = editor.frame
	check(frame:IsShown() and frame.current:IsShown() and not frame.title.text:find("Private Name"), "No masked account title")
	contact.knownCharacterAppearOffline = true
	known:PopulateMenu(root, contact); root.callback()
	check(not frame.current:IsShown() and not frame.title.text:find("Leaf"), "A hidden login is never used as the account title")
	contact.knownCharacterAppearOffline = nil
	known:PopulateMenu(root, contact); root.callback()
	frame.current:Click()
	equal(editor.selected, "leaf-home", "Link current selects the visible character")
	check(frame.picker:IsShown(), "A manual character with no class offers a picker")
	frame.picker.choose(11)
	frame.options[2].star:Click()
	equal(editor.entry.preferredSpec, 105, "A star selects its specialization")
	frame.picker.choose(6)
	frame.prompt.cancel:Click()
	equal(editor.entry.preferredSpec, 105, "Cancelling a class change preserves the star")
	frame.picker.choose(6)
	frame.prompt.accept:Click()
	check(editor.entry.specClass == 6 and not editor.entry.specs and not editor.entry.preferredSpec, "Confirmed class change clears choices")
	frame.main:Click()
	check(frame:IsShown() and editor.isMain, "Main selection stays in place")
	frame.add:Click()
	frame.prompt.input:SetText("Rune-Home")
	frame.prompt.accept:Click()
	check(frame:IsShown() and editor.selected == "rune-home" and frame.prompt.input.text == "", "Adding selects the new row and clears input")
	frame.list[1]:Click()
	equal(editor.selected, "leaf-home", "Click selects the correct list row")
	frame.options[1]:Click()
	check(frame.options[1].check.checked and frame.roles.text:find("Tank"), "Visible role summary follows selection")
	known:SetSetting("observeBattleNet", true)
	known:PopulateMenu(root, contact); root.callback()
	frame.remove:Click()
	frame.prompt.cancel:Click()
	equal(#known:GetEntries(contact), 2, "Unlink requires confirmation")
	frame.remove:Click()
	frame.prompt.accept:Click()
	equal(#known:GetEntries(contact), 1, "Confirmed unlink removes one row")
	check(not frame.resume:IsShown(), "A single exclusion is not a contact-wide pause")
	check(not known:Resume(editor.session.subject), "Resume cannot erase individual exclusions")
	frame.current:Click()
	check(not editor.entry.specs, "Explicit re-link starts with no stale choices")
	frame.forget:Click(); frame.prompt.accept:Click()
	check(frame.resume:IsShown() and not editor.entry, "An account-wide pause is reversible in the empty editor")
	frame.resume:Click()
	check(not frame.resume:IsShown(), "Resuming clears a contact-wide pause")
	frame.current:Click()
	frame.add:Click(); frame.prompt.input:SetText("Never-Persist")
	callbacks.PLAYER_REGEN_DISABLED()
	check(not frame:IsShown() and not editor.session and frame.name.text == "" and frame.prompt.input.text == "", "Close clears names and draft")
	local n = created
	known:PopulateMenu(root, contact); root.callback()
	check(editor.frame == frame and n == created, "Reopen reuses the same controls")
	known:HideSurfaces()
	editor:ShowColors()
	check(editor.colors and not editor.session and not frame.main:IsShown(), "Colors open without a captured friend")
	frame.options[1]:Click(); change(0, 1, 0)
	check(known:GetStore(false).specColors[frame.options[1].choice.id] == "00ff00", "Palette writes only the selected spec")
	frame.reset:Click()
	check(not known:GetStore(false).specColors, "Reset returns current class to defaults")
	editor:Hide()
	BFL.IsClassicEra = true
	known:PopulateMenu(root, contact); root.callback()
	check(not frame.options[1].star:IsShown() and frame.options[1].icon.texture == "TANK", "Classic renders direct roles without spec stars")
	frame.options[1]:Click()
	check(known:GetSpecSummary(contact).accountroles == "Tank", "Classic roles work in the production editor")
	editor:Hide()
	known:ClearAll()
	-- Forever exposes the Mainline spec APIs but uses talent trees. Even a
	-- populated class catalog must not replace the three manual roles.
	BFL.IsClassicEra, BFL.IsForever, env.WOW_PROJECT_ID = false, true, 18
	BFL.AreRegionalUniqueNamesEnabled = function() return true end
	env.LOCALIZED_CLASS_NAMES_MALE.MAGE = "Mage"
	env.C_SpecializationInfo.GetAllClassIDs = function() return { 8, 11 } end
	execute(read("Modules/KnownCharacterSpecs.lua"), "KnownCharacterSpecs")
	local forever = { type = "bnet", battleTag = "Roles#123", connected = true, gameAccountInfo = game("Leaf Moon", "Ignored") }
	local beforeRoles = calls
	check(not known:HasSpecCatalog(), "Forever uses direct roles even with the Mainline spec APIs")
	known:PopulateMenu(root, forever); root.callback()
	frame.current:Click()
	equal(editor.selected, "leaf moon", "Forever links the current regional character")
	frame.picker.choose(8)
	equal(editor.entry.specClass, 8, "Set a class before the first observation")
	equal(frame.subtitle.text, BFL.L.KC_CHARACTER_ROLES, "Forever shows character roles")
	for i, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
		local row = frame.options[i]
		check(row:IsShown() and row.choice.id == role and not row.star:IsShown(), "Direct role without a star: " .. role)
	end
	check(not frame.notice:IsShown() and frame.preference.text == "", "No unavailable or preferred spec message")
	frame.options[1]:Click(); frame.options[2]:Click()
	editor:Hide()
	editor:ShowColors()
	check(not frame:IsShown(), "Forever has no spec palette")
	forever.gameAccountInfo.className = "Druid"
	known:SetSetting("observeBattleNet", true)
	known:ObserveAccount(forever)
	known:Sanitize(known:GetStore(false))
	known:PopulateMenu(root, forever); root.callback()
	equal(editor.class.id, 11, "The observed class replaces the manually selected class")
	check(frame.options[1].check.checked and frame.options[2].check.checked, "A corrected class keeps both direct roles checked")
	editor:Hide()
	local roles = known:GetSpecSummary(forever)
	check(roles and roles.rolesOnly and roles.accountroles == "Tank, Healer" and roles.charspecs:find("Healer"),
		"Forever keeps multiple roles for the table after reloading")
	local lines = table.concat(known:GetTooltipLines(forever), "\n")
	check(lines:find(BFL.L.KC_CHARACTER_ROLES, 1, true) and lines:find("Tank, Healer", 1, true), "Forever tooltip uses role labels")
	equal(calls, beforeRoles, "Forever never queries class specialization counts")
	known:ClearAll()
	BFL.IsClassicEra, BFL.IsForever, env.WOW_PROJECT_ID = true, false, 1
	BFL.AreRegionalUniqueNamesEnabled = function() return false end
	local offline = { type = "wow", name = "Anchor-Home", connected = false }
	known:AddManual(offline, "Second-Home")
	known:Remove(offline, "Anchor-Home")
	known:AddManual(offline, "Third-Home")
	equal(#known:GetEntries(offline), 2, "Adding a character never silently relinks an explicitly removed WoW anchor")
	known:PopulateMenu(root, offline); root.callback()
	frame.current:Click()
	for _, item in ipairs(frame.list) do
		check(not item.detail.text:find(BFL.L.ONLINE_STATUS, 1, true), "An offline WoW friend is never shown as online")
	end
	editor:Hide()
	known:ClearAll()
	for i = 1, 200 do
		local user = { type = "bnet", battleTag = "Tester" .. i .. "#1177" }
		check(known:AddManual(user, "Test-Home") and known:Remove(user, "Test-Home"), "A removed contact releases its history slot")
	end
	known:Sanitize(known:GetStore(false))
	check(known:AddManual(friend, "Fresh-Home"), "An empty history can accept a new contact after 200 exclusions")
	local previous = known:GetStore(false)
	local own = known:FindOwner(friend)
	previous.contacts[own].blocked = true
	known:Sanitize(previous)
	check(previous.suppressed[own] == true and not previous.contacts[own].blocked, "Old contact-wide blocks survive migration")
	known:ClearAll()
	check(not next(previous.suppressed), "Erase removes all suppressions")
end
io.write("[OK] Known characters smoke: " .. assertions .. " assertions (production module/callbacks, mocked engine; live taint QA required)\n")
