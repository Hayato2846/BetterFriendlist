-- Lua 5.4: lua tools/BFL-SettingsReliabilitySmoke.lua <repo>
-- Regression gate for persistence, native tag acknowledgements and live settings.
-- Isolated profiles and production callbacks; no WoW or SavedVariables access.
-- Custom editors, native rendering and actual server delivery are not simulated.
local root = arg[1] or "."
local checks = 0
local function equal(actual, expected, message)
	checks = checks + 1
	assert(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local BFL = { modules = {}, VERSION = "3.0.2-dev", IsMainline = true, IsRetail = true,
	UI = { CONSTANTS = { MAX_RECURSION_DEPTH = 10 } } }
BFL.Modules = BFL.modules
BFL.L = setmetatable({}, { __index = function(_, key) return key end })
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
function BFL:GetModule(name) return self.modules[name] end
-- Window companions are executed by the tests that need them.
function BFL:GetWindow(name) return self.modules[name] end
function BFL:IsWindowAvailable() return true end
function BFL:RegisterLocale() end
BFL.DebugPrint = function() end
function BFL:ForceRefreshFriendsList() end
local events = {}
function BFL:RegisterEventCallback(event, callback, priority)
	events[event] = events[event] or {}; events[event][#events[event] + 1] = { callback, priority }
end
function BFL.GetNumWoWFriends() return 0 end
function BFL:NormalizeWoWFriendName(name) return name end
function BFL:IsSecret() return false end
local env = setmetatable({ SlashCmdList = {}, StaticPopupDialogs = {},
	BNGetNumFriends = function() return 0 end, GetNormalizedRealmName = function() return "AuditRealm" end,
	C_Timer = { After = function() end }, BFL_LOCALE_ENUS = BFL.L,
	StaticPopup_Show = function() return {} end, WOW_PROJECT_ID = 1,
	GetCurrentRegion = function() return 1 end, GetTime = function() return 10 end, time = os.time,
	GetLocale = function() return "enUS" end,
}, { __index = _G })
env._G = env
-- This generic persistence sweep models explicit consent. Dedicated diagnostic
-- tests separately exercise pending, cancellation and stale confirmations.
env.StaticPopup_Show = function(name)
	if name == "BETTERFRIENDLIST_BLIZZARD_DIAGNOSTICS_CONFIRM" then
		env.StaticPopupDialogs[name].OnAccept()
	end
	return {}
end
function env.wipe(target) for key in pairs(target) do target[key] = nil end; return target end
function env.CopyTable(value)
	if type(value) ~= "table" then return value end
	local result = {}; for key, child in pairs(value) do result[key] = env.CopyTable(child) end; return result
end
function env.strtrim(value) return value:match("^%s*(.-)%s*$") end
local function execute(path) return assert(loadfile(root .. "/" .. path, "t", env))("BetterFriendlist", BFL) end
execute("Locales/enUS.lua")
execute("BetterFriendlist_Settings/Utils/Encoding.lua")
execute("BetterFriendlist_Settings/Utils/ProfileCodec.lua")
execute("Utils/ClassicCompat.lua")
execute("Utils/FontManager.lua")
execute("Modules/ThemePalette.lua")
execute("Modules/ThemeManager.lua")
execute("Modules/Database.lua")
execute("Modules/Groups.lua")
execute("Modules/SettingsScroll.lua")
execute("Modules/FilterSortRegistry.lua")
execute("Modules/Settings.lua")
execute("BetterFriendlist_Settings/Modules/ProfileTransfer.lua")
execute("Modules/FriendTags.lua")
execute("Modules/ContactIdentity.lua")
execute("Modules/ContactMemory.lua")
execute("Modules/KnownCharacters.lua")
execute("Modules/AutoRaidAssist.lua")
execute("Modules/FrameSettings.lua")
env.BetterFriendlistDB = { taintFreeWhisper = true,
	tableLayouts = { groupHeaderColors = { favorites = { .2, .3, .4, 0 } } } }
BFL.modules.DB:Initialize()
equal(BFL.modules.Groups:GetHeaderBackground("favorites").a, 0, "Table-build background migrates with zero opacity")
equal(BFL.modules.DB:Get("tableLayouts").groupHeaderColors, nil, "retired Table copy is removed")
local oldHeaderBackup = assert(BFL.modules.DB:PrepareImportedProfile({
	exportVersion = 3, customGroups = {}, friendGroups = {},
	tableLayouts = { groupHeaderColors = { favorites = { .2, .3, .4, .5 }, nogroup = { .1, .2, .3, .4 } } },
	groupHeaderBackgrounds = { favorites = { r = .5, g = .4, b = .3, a = .2 } },
}))
equal(oldHeaderBackup.groupHeaderBackgrounds.nogroup.a, .4, "profile import migrates backgrounds from a QA Table layout")
equal(oldHeaderBackup.groupHeaderBackgrounds.favorites.a, .2, "a central background takes precedence on import")
equal(oldHeaderBackup.tableLayouts.groupHeaderColors, nil, "import removes the retired Table copy")
equal(BFL.modules.DB:Get("hideThemeAvatar"), true, "Themes hide the avatar by default")
for _, theme in ipairs({ "dark", "custom", "elvui", "ellesmereui" }) do
	equal(BFL:IsThemeAvatarHidden(theme), true, theme .. " starts with the avatar hidden")
	equal(BFL.modules.ThemePalette:GetAvatarVisibility(theme), 0, theme .. " reports zero avatar visibility")
end
equal(BFL:IsThemeAvatarHidden("blizzard"), false, "The Blizzard theme keeps its avatar")
BFL.modules.DB:Set("hideThemeAvatar", false)
for _, theme in ipairs({ "dark", "custom", "elvui", "ellesmereui" }) do
	equal(BFL:IsThemeAvatarHidden(theme), false, theme .. " can show the avatar again")
end
BFL.modules.DB:Set("hideThemeAvatar", true)
equal(env.BetterFriendlistDB.taintFreeWhisper, nil, "upgrading removes the retired whisper setting")
local oldWhisperBackup = assert(BFL.modules.DB:PrepareImportedProfile({
	exportVersion = 3, customGroups = {}, friendGroups = {}, taintFreeWhisper = true,
}))
equal(oldWhisperBackup.taintFreeWhisper, nil, "full backups cannot restore the retired whisper setting")
BFL.modules.FrameSettings:Initialize()
-- Test the deployed settings paths.
local versionBeforeGroupChange = BFL.SettingsVersion
BFL.modules.DB:SaveCustomGroup("custom_audit", { name = "Audit" })
equal(BFL.SettingsVersion, versionBeforeGroupChange + 1, "group saves invalidate open and cached Settings")
BFL.modules.DB:DeleteCustomGroup("custom_audit")
equal(BFL.SettingsVersion, versionBeforeGroupChange + 2, "group deletions invalidate open and cached Settings")

do
	local groups = BFL.modules.Groups
	local favorite = { groupId = "favorites", elementData = {}, HeaderText = {}, IsVisible = function() return true end }
	local other = { groupId = "nogroup", elementData = {}, HeaderText = {}, IsVisible = function() return true end }
	local friendCard = { groupId = "favorites", elementData = {}, IsVisible = function() return true end }
	local previews = 0
	BFL.modules.FriendsList = {
		scrollBox = {
			IsVisible = function() return true end,
			ForEachFrame = function(_, update) update(favorite); update(other); update(friendCard) end,
		},
		classicHeaderPool = { favorite, other },
		UpdateGroupHeaderButton = function(_, button, data)
			equal(button, favorite, "only the edited group's visible header is refreshed")
			equal(data, favorite.elementData, "the current display data is reused")
			previews = previews + 1
		end,
	}
	groups:SetHeaderBackground("favorites", { r = .1, g = .2, b = .3, a = 0 })
	equal(groups:GetHeaderBackground("favorites").a, 0, "chosen opacity persists")
	BFL.modules.FriendsList.scrollBox = nil
	groups:SetHeaderBackground("favorites", nil)
	equal(groups:GetHeaderBackground("favorites"), nil, "reset removes the selected group's override")
	equal(previews, 2, "both ScrollBox and legacy pools update the visible header")
	BFL.modules.FriendsList = nil
	groups:SetHeaderBackground("custom_audit", { r = .3, g = .2, b = .1 })
	BFL.modules.DB:DeleteCustomGroup("custom_audit")
	equal(groups:GetHeaderBackground("custom_audit"), nil, "deleting a group discards its background")
end

-- Supply only addon-owned frame geometry for size/scale persistence.
local uiScale, frameScale = 1, 1
env.UIParent = {
	GetEffectiveScale = function() return uiScale end,
	GetWidth = function() return 1800 / uiScale end,
	GetHeight = function() return 1080 / uiScale end,
}
env.InCombatLockdown = function() return false end
local restoredPosition, clampingPasses = nil, 0
local frameWidth, frameHeight = 415, 570
BFL.MainFrame = {
	SetClampedToScreen = function(_, enabled) assert(enabled); clampingPasses = clampingPasses + 1 end,
	GetWidth = function() return frameWidth end,
	GetHeight = function() return frameHeight end,
	SetSize = function(_, width, height) frameWidth, frameHeight = width, height end,
	GetScale = function() return frameScale end,
	SetScale = function(_, scale) frameScale = scale end,
	ClearAllPoints = function() restoredPosition = nil end,
	SetPoint = function(_, point, _, relativePoint, x, y)
		restoredPosition = { point, relativePoint, x, y }
	end,
}

local scheduled
local timerAfter = env.C_Timer.After
env.C_Timer.After = function(_, callback) scheduled = callback end
local FrameSettings = BFL.modules.FrameSettings
FrameSettings.db.mainFramePosition.Shared = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 120, y = -90 }
FrameSettings:OnPlayerLogin()
scheduled()
FrameSettings:ApplyScale(1.25)
uiScale = 0.75
events.DISPLAY_SIZE_CHANGED[1][1]()
events.UI_SCALE_CHANGED[1][1]()
scheduled()
equal(uiScale * frameScale, 1.25, "display changes preserve the effective window scale")
assert(clampingPasses > 0, "display changes must refresh the frame's screen bounds")
equal(env.BetterFriendlistDB.windowScale, 1.25, "display changes preserve the saved window scale")
equal(restoredPosition[1], "TOPLEFT", "display changes restore the saved anchor")
equal(restoredPosition[3], 120, "display changes restore the saved horizontal position")
equal(restoredPosition[4], -90, "display changes restore the saved vertical position")

uiScale = 0.5
events.CVAR_UPDATE[1][1]("uiScale")
events.UI_SCALE_CHANGED[1][1]()
scheduled()
equal(frameScale, 1.25, "explicit WoW UI scaling resets the scale reference")
env.C_Timer.After = timerAfter
-- Native tag writes are asynchronous: retain the old readable API snapshot
-- until an explicit server acknowledgement is simulated.
env.Enum = { BattleNetFriendTag = { Raiding = 2 } }
env.C_BattleNet = { AreFriendTagsEnabled = function() return true end, SetFriendTags = function() end,
	GetFriendAccountInfo = function() end }
local tags = BFL.modules.FriendTags
tags:Initialize()
assert(tags:AreBlizzardTagsEnabled(), "Native tag fixture must exercise the real enabled path")
local timers = {}
env.C_Timer.After = function(delay, callback) timers[#timers + 1] = { delay = delay, callback = callback } end
local friend = { type = "bnet", uid = "bnet_Audit#1234", battleTag = "Audit#1234", bnetAccountID = 42, friendTags = { 2 } }
assert(tags:SetBlizzardTagsForFriend(friend, {}, { userInitiated = true }))
local afterRemove = tags:GetBlizzardTagIdSetForFriend(friend)
equal(afterRemove["blizzard:raiding"], nil, "final native tag removal takes effect before acknowledgement")
friend.friendTags = {}
assert(tags:SetBlizzardTagsForFriend(friend, { ["blizzard:raiding"] = true }, { userInitiated = true }))
BFL.modules.FriendsList = { GetLastBNetFriendInfoEventTagsChanged = function() return false end }
for _, entry in ipairs(events.BN_FRIEND_INFO_CHANGED or {}) do if entry[2] == 85 then entry[1](99) end end
local afterOtherFriend = tags:GetBlizzardTagIdSetForFriend(friend)
equal(afterOtherFriend["blizzard:raiding"], true, "unrelated friend events preserve the pending edit")
local uid = tags:GetFriendUID(friend)
local other = { type = "bnet", uid = "bnet_Other#1234", battleTag = "Other#1234", bnetAccountID = 43, friendTags = {} }
assert(tags:SetBlizzardTagsForFriend(other, { ["blizzard:pvp"] = true }, { userInitiated = true }))
for _, entry in ipairs(events.BN_FRIEND_INFO_CHANGED or {}) do if entry[2] == 85 then entry[1](nil) end end
equal(tags:GetBlizzardTagIdSetForFriend(other)["blizzard:pvp"], true, "unknown events do not discard another pending account")
timers[1].callback()
equal(tags:GetBlizzardTagIdSetForFriend(friend)["blizzard:raiding"], true, "an obsolete removal timeout cannot undo the newer addition")
friend.friendTags = { 2 }
tags:InvalidateFriendAssignment(friend)
equal(tags:GetBlizzardTagIdSetForFriend(friend)["blizzard:raiding"], true, "matching native snapshot acknowledges the edit")
equal(tags.pendingBlizzardTagSets[uid], nil, "acknowledged native write releases its pending set")
equal(tags:GetBlizzardTagIdSetForFriend(other)["blizzard:pvp"], true, "one acknowledgement leaves the other account intact")

assert(tags:SetBlizzardTagsForFriend(friend, { ["blizzard:pvp"] = true }, { userInitiated = true }))
local olderWrite = timers[#timers]
assert(tags:SetBlizzardTagsForFriend(friend, {}, { userInitiated = true }))
local latestWrite = timers[#timers]
olderWrite.callback()
equal(tags:GetBlizzardTagIdSetForFriend(friend)["blizzard:pvp"], nil, "rapid toggles keep the latest empty selection")
equal(tags:GetBlizzardTagIdSetForFriend(friend)["blizzard:raiding"], nil, "old server state cannot restore a removed tag while pending")
equal(latestWrite.delay, 10, "unacknowledged optimistic display is bounded")
latestWrite.callback()
equal(tags:GetBlizzardTagIdSetForFriend(friend)["blizzard:raiding"], true, "missing server acknowledgement eventually restores authoritative data")

assert(tags:SetBlizzardTagsForFriend(friend, {}, { userInitiated = true }))
local beforeImport = timers[#timers]
tags:OnDatabaseImported()
assert(tags:SetBlizzardTagsForFriend(friend, { ["blizzard:pvp"] = true }, { userInitiated = true }))
beforeImport.callback()
equal(tags:GetBlizzardTagIdSetForFriend(friend)["blizzard:pvp"], true, "a callback predating import cannot clear a new pending edit")
BFL.modules.FriendsList = nil

-- Verify live Streamer Mode updates without drawing UI.
local streamerUpdates = 0
BFL.modules.StreamerMode = { UpdateState = function() streamerUpdates = streamerUpdates + 1 end }
local db = BFL.modules.DB

-- Actual Broker formatter and the production settings callback at a fixed clock.
execute("Utils/BrokerUtils.lua")
env.CreateFrame = function()
	return { SetSize = function() end, EnableMouse = function() end, SetFrameStrata = function() end, Hide = function() end }
end
local brokerFile = assert(io.open(root .. "/Modules/Broker.lua", "rb"))
local brokerSource = brokerFile:read("*a"); brokerFile:close()
brokerSource = brokerSource:gsub("return Broker%s*$", "return function(value) dataObject = value end")
local setDataObject = assert(load(brokerSource, "@production Broker audit", "t", env))("BetterFriendlist", BFL)
local brokerObject = {}
setDataObject(brokerObject)
db:Set("brokerShowGroups", false)
db:Set("brokerShowLabel", false)
db:Set("brokerShowTotal", true)
BFL.modules.Broker:UpdateBrokerText(true)
local before = brokerObject.text
local scheduled = 0
env.C_Timer.After = function() scheduled = scheduled + 1 end
-- The real guild module keeps active filter/sort state apart from the DB.
execute("Modules/GuildFrame.lua")
assert(loadfile(root .. "/BetterFriendlist_DirectoryViews/GuildWindow.lua", "t", env))(
	"BetterFriendlist_DirectoryViews", { BFL = BFL })
db:Set("guildTabFilterMode", "online")
db:Set("guildTabSortMode", "rank")
local guild = BFL.modules.GuildFrame
guild:Initialize()
do
	local member = { name = "Ada", fullName = "Ada-Realm", online = true, settingsSample = true, sampleNickname = "Klee" }
	local visible = true
	guild.settingsSampleDB = { Get = function() return visible end }
	guild.searchText = "klee"
	assert(guild:PassesFilter(member), "Visible nickname must match")
	visible = false
	assert(not guild:PassesFilter(member), "Disabled nicknames stay out of search")
	guild.searchText = "ada"
	assert(guild:PassesFilter(member), "Character names still match")
	guild.settingsSampleDB, guild.searchText = nil, ""
end
-- Execute the real legacy UI wiring, capturing native-independent callbacks.
local settingsFile = assert(io.open(root .. "/BetterFriendlist_Settings/Modules/SettingsTabs.lua", "rb"))
local settingsSource = settingsFile:read("*a"):gsub("\r\n", "\n"); settingsFile:close()
local brokerSettingsFile = assert(io.open(root .. "/BetterFriendlist_Settings/Modules/BrokerSettingsTab.lua", "rb"))
local brokerSettingsSource = brokerSettingsFile:read("*a"):gsub("\r\n", "\n"); brokerSettingsFile:close()
local function between(source, first, last)
	local start = assert(source:find(first, 1, true), first)
	return source:sub(start, assert(source:find(last, start + #first, true), last) - 1)
end
local captured = {}
local function capture(_, _, label, _, callback)
	local control = { label = label, callback = callback, SetTooltip = function() end }
	captured[#captured + 1] = control
	return control
end
env.BFL, env.DB, env.self, env.L, env.tab, env.allFrames = BFL, db, BFL.modules.Settings, BFL.L, {}, {}
env.Components = { CreateCheckbox = capture, CreateInput = capture,
	CreateDropdown = function(_, _, label, _, _, callback) return capture(nil, nil, label, nil, callback) end }
local function legacyCallback(section, first, last, source)
	captured = {}
	source = source or settingsSource
	local start = assert(source:find(section, 1, true))
	source = source:sub(start)
	assert(load(between(source, first, last), "@production legacy settings wiring", "t", env))()
	assert(#captured == 1, "expected exactly one real legacy control")
	return captured[1].callback
end
local legacyStreamer = legacyCallback("function Settings:RefreshStreamerTab()", "local enableToggle =", "\n\t-- Header: Privacy Options")
local legacyHeader = legacyCallback("function Settings:RefreshStreamerTab()", "local headerBox =", "\n\t-- 3. Name Formatting")
for _, value in ipairs({ true, false, true }) do
	local beforeUpdates = streamerUpdates
	legacyStreamer(value)
	equal(db:Get("showStreamerModeButton"), value, "legacy streamer checkbox persists immediately")
	equal(streamerUpdates, beforeUpdates + 1, "legacy streamer checkbox applies immediately")
end
legacyHeader("Legacy header")
equal(db:Get("streamerModeHeaderText"), "Legacy header", "legacy header input uses the shared callback")
captured = {}
local guildStart = assert(settingsSource:find("function Settings:RefreshGuildTab()", 1, true))
local guildSettings = settingsSource:sub(guildStart)
assert(load(between(guildSettings, "local filterOptions =", "local visualRow ="), "@production legacy guild dropdowns", "t", env))()
equal(#captured, 2, "both actual legacy guild dropdown callbacks were captured")
for _, pair in ipairs({ { "all", "level" }, { "offline", "name" }, { "online", "rank" } }) do
	captured[1].callback(pair[1]); captured[2].callback(pair[2])
	equal(guild.filterMode, pair[1], "legacy guild filter changes the active state")
	equal(guild.sortMode, pair[2], "legacy guild sort changes the active state")
	equal(db:Get("guildTabFilterMode"), pair[1], "legacy guild filter persists")
	equal(db:Get("guildTabSortMode"), pair[2], "legacy guild sort persists")
end

equal(before, "0/0", "broker fixture starts with totals")
local legacyTotals = legacyCallback("local function AppendFriendsBrokerControls(", "local showTotal =", "\n\t\tshowTotal:SetTooltip", brokerSettingsSource)
for _, value in ipairs({ true, false, true, false }) do
	legacyTotals(value)
	equal(brokerObject.text, value and "0/0" or "0", "legacy broker totals apply within the same 100ms window")
end

-- The Guild Broker has a separate throttle; verify both real settings paths.
local guildBrokerFile = assert(io.open(root .. "/Modules/GuildBroker.lua", "rb"))
local guildBrokerSource = guildBrokerFile:read("*a"); guildBrokerFile:close()
guildBrokerSource = guildBrokerSource:gsub("return GuildBroker%s*$", "return function(value) dataObject = value end")
local setGuildObject = assert(load(guildBrokerSource, "@production GuildBroker audit", "t", env))("BetterFriendlist", BFL)
local guildObject = {}; setGuildObject(guildObject)
env.IsInGuild = function() return true end
BFL.modules.GuildBroker.GetGuildCounts = function() return 3, 6 end
BFL.modules.GuildBroker.RequestApplicantCountUpdate = function() end
db:Set("guildBrokerShowLabel", false); db:Set("guildBrokerShowApplicants", false); db:Set("guildBrokerExcludeSelf", false)
local legacyGuildTotals = legacyCallback("local function AppendGuildBrokerControls(", "local guildShowTotal =", "\n\t\ttable.insert(allFrames, guildShowTotal)", brokerSettingsSource)
for _, value in ipairs({ true, false, true, false }) do
	legacyGuildTotals(value)
	equal(guildObject.text, value and "3/6" or "3", "legacy Guild Broker totals apply immediately")
end

-- With a healthy hidden guild tab, visual settings must invalidate warm rows
-- before the next show; ordinary Refresh deliberately keeps these caches.
BFL.IsGuildTabEnabled = function() return true end

local visualSource = between(guildSettings, "local function RefreshGuildFrame()", "\n\tend\n")
	.. "\n\tend\n" .. between(guildSettings, "local visualRow =", "\n\ttable.insert(allFrames, visualRow)")
local visualCallbacks = {}
env.Components.CreateDoubleCheckbox = function(_, _, classIcons, nicknames)
	visualCallbacks[1], visualCallbacks[2] = classIcons.callback, nicknames.callback
end
assert(load(visualSource, "@production guild visual callbacks", "t", env))()
for _, setValue in ipairs(visualCallbacks) do
	guild._displayListDirty, guild._retailScrollBoxDirty, guild._retailScrollBoxVisualDirty = false, false, false
	setValue(false)
	equal(guild._displayListDirty, true, "guild settings invalidate nickname sorting/display structure")
	equal(guild._retailScrollBoxVisualDirty, true, "guild settings invalidate the visible row cache")
end
io.write("[OK] Live settings/tag regressions: " .. checks .. " checks\n")
