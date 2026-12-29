-- lua tools/BFL-NotificationsSmoke.lua .
-- Run the real listener state machine against independent mock frames.
local root = arg[1] or "."
local on, off = "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE"
local count, now, combat, timer, observer, secret = 0, 0, false, nil, nil, {}
local values, cvars, modules = {}, { showToastWindow = false, showToastOnline = true, showToastOffline = true }, {}
local function check(condition, message)
	count = count + 1
	assert(condition, message)
end
local BFL = {}
function GetLocale() return "enUS" end
assert(loadfile(root .. "/Locales/Locales.lua"))("BetterFriendlist", BFL)
assert(loadfile(root .. "/Locales/enUS.lua"))("BetterFriendlist", BFL)
function BFL:RegisterModule(name, module) modules[name] = module return module end
function BFL:GetModule(name) return modules[name] end
function BFL:IsSecret(value) return value == secret end
SlashCmdList = {}
assert(loadfile(root .. "/Utils/ClassicCompat.lua"))("BetterFriendlist", BFL)
assert(loadfile(root .. "/Utils/ClassUtils.lua"))("BetterFriendlist", BFL)
RAID_CLASS_COLORS = { MAGE = { r = 63 / 255, g = 199 / 255, b = 235 / 255 } }
LOCALIZED_CLASS_NAMES_FEMALE = { MAGE = "Magierin" }
modules.DB = {
	Get = function(_, key) return values[key] end,
	Set = function(_, key, value) values[key] = value end,
}
function GetTime() return now end
function InCombatLockdown() return combat end
function GetCVarBool(key) return cvars[key] end
function SetCVar() error("Unexpected CVar write") end
Enum = { ForbiddenAspect = { EventRegistrations = 2 } }
local function frame()
	local f = { events = {} }
	function f:HasAnyForbiddenAspects() return self.blocked or false end
	function f:IsEventRegistered(event) return self.events[event] == true end
	function f:RegisterEvent(event)
		if self.failRegister then return end
		self.events[event] = true
	end
	function f:UnregisterEvent(event)
		if self.failRemove then return end
		self.events[event] = nil
	end
	function f:UnregisterAllEvents() self.events = {} end
	function f:SetScript(_, handler) self.dispatch = handler end
	return f
end
BNToastFrame = frame()
local native = BNToastFrame.events
native.BN_FRIEND_INVITE_ADDED, native.BN_CUSTOM_MESSAGE_CHANGED = true, true
function CreateFrame()
	check(not observer, "allocated a second observer")
	observer = frame()
	return observer
end
C_Timer = { NewTimer = function(_, callback)
	check(timer == nil, "parallel timers")
	timer = callback
	return { Cancel = function() timer = nil end }
end }
local function flush()
	now = now + 0.26
	if timer then timer() end
end
local function send(event, ...)
	if observer.events[event] then observer:dispatch(event, ...) end
end
local accounts, visible, shown = {}, nil, 0
C_BattleNet = { GetAccountInfoByID = function(id) return accounts[id] end }
local function presence(id, state, companion)
	accounts[id] = {
		bnetAccountID = id, isFriend = true, battleTag = "Mira#123", note = "private", accountName = "real",
		gameAccountInfo = { isOnline = state, clientProgram = "WoW", characterName = "Selya", classFilename = "MAGE" },
	}
	send(state and on or off, id, companion)
end
BFL.StreamerMode = { ShouldMaskFriend = function(self) return self.active end }
modules.FriendsList = {
	UpdateSettingsCache = function() end,
	GetReadableInviteField = function(_, record, key)
		if record and record ~= secret and record[key] ~= secret then return record[key] end
	end,
	GetDisplayName = function(self, friend)
		if BFL.IsForever and friend.friendLevel == 3 then
			check(friend.accountName == "Player" and friend.titleCustomName == "Mira", "Forever Title name")
			return friend.titleCustomName
		end
		check(self.backgroundRoster and not friend.note and not friend.accountName, "private data in display record")
		check(not friend.gameAccountInfo.richPresence, "private activity in display record")
		if self.includeGame then return "Mira " .. self:GetFormatGameName(friend) end
		return friend.characterName and modules.FriendsList.sampleName or "Mira"
	end,
	GetFormatGameName = function(_, friend)
		return BFL.GetGameName(friend.gameAccountInfo.clientProgram) or ""
	end,
}
assert(loadfile(root .. "/Modules/Notifications.lua"))("BetterFriendlist", BFL)
local module = modules.Notifications
function module:ShowToast(online, name, detail, live, fields)
	check(live and name:find("Mira") and not visible, "invalid or overlapping presence toast")
	visible, shown = { online = online, name = name, detail = detail, fields = fields }, shown + 1
end
function module:HideToast() visible = nil end
module:OnPlayerLogin()
check(not observer and not timer and next(values) == nil, "default mode should be dormant")
values.toastOnline, values.toastOffline = "bfl", "bfl"
module:ApplySettings(true)
presence(11, true)
check(not timer, "login noise")
now = 6
presence(11, true, true)
send(on, secret)
send(on, 11, secret)
check(not timer, "companion or restricted event")
presence(11, true)
presence(11, true)
flush()
check(shown == 1 and visible.online and visible.detail:find("Selya"), "online with disabled native window")
presence(11, true)
presence(12, true)
presence(12, false)
module:Dismiss()
check(shown == 2 and not visible.online and visible.detail == "" and not visible.fields.classFile,
	"coalesce and replace stale direction")
presence(13, true)
accounts[13].gameAccountInfo.isOnline = false
module:Dismiss()
check(not visible and shown == 2, "stale snapshot")
presence(14, false)
flush()
check(visible and not visible.online, "offline with disabled native window")
presence(15, true)
module:Clear()
check(not visible and not timer, "privacy change clears pending items")
BFL.StreamerMode.active = true
presence(16, true)
flush()
check(visible and visible.detail == "" and not visible.fields.classFile, "private detail in streamer mode")
send("BN_DISCONNECTED")
presence(17, true)
send("BN_CONNECTED")
presence(17, true)
check(not timer and not visible, "reconnect storm")
now = now + 6
BFL.IsClassic = true
presence(17, true, true)
flush()
check(visible, "Classic companion behavior")
BFL.IsClassic = false
values.toastOnline, values.toastOffline = nil, nil
module:ApplySettings()
check(not visible and not native[on] and not native[off] and not next(observer.events), "invented native listeners")

-- WoW can change the master switch without running BNToastMixin:EnableToasts.
-- Only an explicit return of the corresponding direction may add a listener.
local function choose(key, value)
	values[key] = value
	module:ApplySettings(key)
end
choose("toastOnline", "bfl")
choose("toastOffline", "off")
cvars.showToastWindow = true
send("CVAR_UPDATE", "showToastWindow")
check(not native[on] and not native[off], "WoW switch alone must not end the takeover")
choose("toastOnline", "blizzard")
check(native[on] and not native[off], "late master enable did not return Online independently")
combat = true
choose("toastOffline", "blizzard")
check(not native[off] and observer.events.PLAYER_REGEN_ENABLED, "late handback in combat not deferred")
combat = false
send("PLAYER_REGEN_ENABLED")
check(native[on] and native[off] and not next(observer.events), "late Offline handback failed after combat")

-- If the listener was already absent despite active settings, leave it alone.
native[on], native[off] = nil, nil
choose("toastOnline", "bfl")
-- An external suppression at entry stays external over a later CVar cycle.
cvars.showToastWindow = false
send("CVAR_UPDATE", "showToastWindow")
cvars.showToastWindow = true
send("CVAR_UPDATE", "showToastWindow")
choose("toastOnline", "blizzard")
check(not native[on], "claimed a listener absent with active CVars")
cvars.showToastOnline = false
choose("toastOnline", "off")
cvars.showToastOnline = true -- no CVAR_UPDATE
choose("toastOnline", "blizzard")
check(native[on] and not native[off], "late per-type enable without CVAR_UPDATE")
native[on], cvars.showToastWindow = nil, false
choose("toastOffline", "bfl")
cvars.showToastWindow = true
combat = true
choose("toastOffline", "blizzard")
cvars.showToastOffline = false
combat = false
send("PLAYER_REGEN_ENABLED")
check(not native[off] and not next(observer.events), "player disabled toast before combat ended")
cvars.showToastOffline = true

-- Imported modes, external reactivation and replacement frames are not
-- evidence that BFL should create a registration on the current frame.
cvars.showToastWindow = false
choose("toastOnline", "bfl")
cvars.showToastWindow, values.toastOnline = true, "blizzard"
module:ApplySettings()
check(not native[on], "import triggered an unsolicited registration")
cvars.showToastWindow = false
choose("toastOnline", "bfl")
cvars.showToastWindow, native[on] = true, true
presence(71, true)
native[on] = nil
choose("toastOnline", "blizzard")
check(not native[on], "reclaimed late enable after observing a foreign listener")
cvars.showToastWindow = false
choose("toastOnline", "bfl")
local originalToast = BNToastFrame
BNToastFrame, cvars.showToastWindow = frame(), true
choose("toastOnline", "blizzard")
check(not BNToastFrame.events[on] and not native[on], "transferred a late enable to a different frame")
BNToastFrame = originalToast

-- Cancel a pending late enable in combat. A profile change after combat
-- must not mistake the canceled request for an event BFL itself removed.
cvars.showToastWindow = false
choose("toastOffline", "off")
cvars.showToastWindow, combat = true, true
choose("toastOffline", "blizzard")
choose("toastOffline", "bfl")
combat = false
send("PLAYER_REGEN_ENABLED")
values.toastOffline = "blizzard"
module:ApplySettings()
check(not native[off] and not next(observer.events), "canceled enable survived into profile import")

native[on], native[off], cvars.showToastWindow = true, true, true
values.toastOnline = "bfl"
module:ApplySettings(true)
check(not native[on] and native[off], "selective handoff")
values.toastOffline = "off"
module:ApplySettings(true)
presence(18, false)
flush()
check(not visible and not native[on] and not native[off], "Off must be silent")
combat = true
values.toastOnline = nil
module:ApplySettings()
check(not native[on] and observer.events.PLAYER_REGEN_ENABLED, "combat restoration not deferred")
combat = false
send("PLAYER_REGEN_ENABLED")
check(native[on] and not native[off], "combat restoration")
cvars.showToastOffline = false
values.toastOffline = nil
module:ApplySettings()
check(not native[off], "restored a listener disabled by player")
values.toastOnline = "bfl"
BNToastFrame.blocked = true
module:ApplySettings(true)
presence(19, true)
flush()
check(not visible and native[on] and not module:CanSelect("toastOnline"), "restricted frame")
BNToastFrame.blocked, BNToastFrame.failRemove = false, true
values.toastOnline = "bfl"
module:ApplySettings(true)
presence(19, true)
flush()
check(not visible and native[on] and values.toastOnline == "blizzard" and not module:CanSelect("toastOnline"),
	"failed removal produced a duplicate or left an active choice")
native[on] = nil
module:ApplySettings("toastOnline")
check(not native[on], "failed removal restored another owner's listener")
native[on], values.toastOnline = true, "bfl"
BNToastFrame.failRemove = false
module:ApplySettings(true)
check(not native[on], "retry after failure")
native[on] = true
presence(19, true)
flush()
check(not visible and native[on], "late Blizzard reactivation")
native[on], values.toastOnline = nil, "blizzard"
module:ApplySettings("toastOnline")
check(not native[on], "reactivation did not release ownership")
values.toastOnline, native[on] = "bfl", true
module:ApplySettings("toastOnline")
native[on] = true
values.toastOffline = "off"
module:ApplySettings("toastOffline")
check(native[on] and values.toastOnline == "blizzard", "unrelated setting reclaimed reactivated native listener")
values.toastOnline, values.toastOffline = "bfl", nil
module:ApplySettings(true)
BNToastFrame.failRegister = true
values.toastOnline = nil
module:ApplySettings()
check(not native[on] and observer.events.CVAR_UPDATE, "lost restoration claim")
BNToastFrame.failRegister = false
send("CVAR_UPDATE", "showToastOnline")
check(native[on] and not next(observer.events), "restoration retry")
check(native.BN_FRIEND_INVITE_ADDED and native.BN_CUSTOM_MESSAGE_CHANGED, "unrelated Blizzard events lost")

-- A real event in combat must not turn a deferred request into a refusal.
combat, values.toastOnline = true, "bfl"
module:ApplySettings("toastOnline")
send("CVAR_UPDATE", "showToastOffline")
check(observer.events.PLAYER_REGEN_ENABLED and values.toastOnline == "bfl", "unrelated CVar canceled pending handoff")
presence(31, true)
flush()
check(native[on] and not visible, "native listener changed or duplicated in combat")
combat = false
send("PLAYER_REGEN_ENABLED")
check(not native[on] and values.toastOnline == "bfl", "combat takeover lost")
combat, native[on] = true, true
send("CVAR_UPDATE", "showToastWindow")
combat = false
send("PLAYER_REGEN_ENABLED")
check(native[on], "combat refresh reclaimed an external registration")

-- The reconnect may happen while both native modes are selected.
values.toastOnline = "bfl"
module:ApplySettings("toastOnline")
send("BN_DISCONNECTED")
values.toastOnline = "blizzard"
module:ApplySettings("toastOnline")
send("BN_CONNECTED")
now = now + 60
values.toastOffline = "bfl"
module:ApplySettings("toastOffline")
BFL.IsForever = true
BFL.IsTitleFriend = function(friend) return friend.friendLevel == 3 end
BFL.GetTitleFriendAccountName = function(friend) return friend.accountName end
BFL.AreTitleFriendCustomNamesEnabled = function() return true end
BFL.GetCustomTitleFriendName = function(id) if id == 33 then return "Mira" end end
presence(33, false)
accounts[33].battleTag, accounts[33].accountName, accounts[33].friendLevel = nil, "Player", 3
flush()
check(visible and not visible.online, "missed reconnect permanently suppressed notifications")
values.toastOffline, BFL.IsForever = nil, false

-- A character/game included in the formatted name must not be repeated.
values.toastOnline = "bfl"
BFL.StreamerMode.active = false
modules.FriendsList.sampleName = "Mira (|cff112233Selya|r) World of Warcraft"
module:ApplySettings(true)
presence(44, true)
flush()
check(visible and visible.detail == "", "duplicate character or game")
module:Clear()
modules.FriendsList.sampleName = nil

-- Only forward a resolved class token. Optional restricted fields must not
-- prevent a later source from identifying a visible WoW character.
for index, case in ipairs({
	{ "MAGE", 1, "Kriegerin", "MAGE" },
	{ secret, 8, "Kriegerin", "MAGE" },
	{ nil, secret, "Magierin", "MAGE" },
	{ secret, secret, secret, nil },
	{ "UNKNOWN", 0, "Unknown", nil },
}) do
	local id = 80 + index
	presence(id, true)
	local game = accounts[id].gameAccountInfo
	game.classFilename, game.classID, game.className = case[1], case[2], case[3]
	flush()
	check(visible and visible.fields.classFile == case[4] and visible.fields.character == "Selya"
		and visible.detail == "Selya  ·  World of Warcraft", "WoW class source " .. index)
	module:Clear()
end

-- A toast never gets free-form activity text. Exercise the fallback that used
-- to expose a Battle.net product ID in the default detail and custom fields.
local function gameToast(id, program, expected, character, includeGame)
	modules.FriendsList.includeGame = includeGame
	presence(id, true)
	local game = accounts[id].gameAccountInfo
	game.clientProgram, game.characterName, game.richPresence = program, character, "private lobby"
	game.subIcon = "variant"
	flush()
	check(visible and visible.fields.game == expected, "expected %game% " .. expected .. ", got "
		.. tostring(visible and visible.fields.game))
	check(visible.detail == (includeGame and "" or expected), "wrong or duplicated game detail")
	check(not visible.fields.classFile, "class metadata leaked into another game")
	if BFL.StreamerMode.active then
		check(not visible.fields.activity and not visible.fields.clientProgram and not visible.fields.subIcon, "masked activity or icon")
	elseif program ~= secret then
		check(visible.fields.activity == "private lobby" and visible.fields.clientProgram == program
			and visible.fields.subIcon == "variant", "missing optional activity or icon data")
	else
		check(not visible.fields.clientProgram and not visible.fields.subIcon and not visible.fields.activity, "restricted presence")
	end
	if includeGame then check(visible.name == "Mira " .. expected, "game missing in formatted name") end
	module:Clear()
	modules.FriendsList.includeGame = nil
end
gameToast(51, "GRY", "Warcraft Rumble")
gameToast(52, "WTCG", "Hearthstone", nil, true)
gameToast(53, "Pro", "Overwatch")
gameToast(54, "Fen", "Diablo IV")
gameToast(55, "ZZZ", "", "ZZZ")
gameToast(56, secret, "")
BFL.StreamerMode.active = true
gameToast(57, "GRY", "")
BFL.StreamerMode.active = false
gameToast(58, "GRY", "Warcraft Rumble", "GRY")
gameToast(59, "GRY", "Warcraft Rumble", "Warcraft Rumble")
presence(62, true)
accounts[62].friendLevel = secret
accounts[62].gameAccountInfo.richPresence = "private lobby"
flush()
check(visible and visible.detail == "" and not visible.fields.activity and not visible.fields.clientProgram,
	"an unreadable friend level must not expose activity, character or icon")
module:Clear()
check(not next(BFL.MissingKeys), "unknown products created missing locale keys")

-- Classic doesn't load FriendsUI. Exercise the actual renderer, including
-- preview, position editor, sound, cleanup and repeated use of the same frame.
local frames, sounds, buttons = 0, 0, {}
APPLY, CANCEL, RESET = "Apply", "Cancel", "Reset"
unpack = unpack or table.unpack
SOUNDKIT = { UI_BNET_TOAST = 9 }
function PlaySound(id) assert(id == 9) sounds = sounds + 1 end
local function noop() end
local function widget()
	local w = { scripts = {} }
	function w:CreateTexture() return widget() end
	function w:CreateFontString() return widget() end
	function w:SetScript(key, value) self.scripts[key] = value end
	function w:SetText(value) self.text = value end
	function w:SetPoint(...) self.point = { ... } end
	function w:SetSize(width, height) self.width, self.height = width, height end
	function w:GetWidth() return self.width end
	function w:GetHeight() return self.height end
	function w:SetScale(scale) self.scale = scale end
	function w:GetScale() return self.scale or 1 end
	function w:Show() self.shown = true end
	function w:Hide() self.shown = false end
	function w:SetShown(value) self.shown = value end
	return setmetatable(w, { __index = function(_, k)
		if k:match("^[A-Z]") then return noop end
	end })
end
function CreateFrame(_, name, parent, template)
	frames = frames + 1
	local w = widget()
	if name then _G[name] = w end
	if template == "UIPanelButtonTemplate" then
		function w:SetText(label) buttons[label] = self end
	end
	return w
end
function BFL:GetEffectiveTheme() return "blizzard" end
BFL.L.NOTIF_NOW_ONLINE, BFL.L.NOTIF_NOW_OFFLINE = "%s online", "%s offline"
UIParent = widget()
UIParent:SetSize(1280, 720)
BFL.IsClassic = true
assert(loadfile(root .. "/Modules/NotificationToast.lua"))("BetterFriendlist", BFL)
values.toastSoundOnline, values.toastSoundOffline = "default", "default"
module:Preview(true, noop)
local card, allocated = BetterFriendlistNotificationToast, frames
check(card.shown and card.controls.shown and sounds == 0, "position editor")
check(card.detail.text == "|cff3fc7ebSelya|r  ·  World of Warcraft", "preview class color")
module:Preview(false)
check(card.shown and not card.controls.shown and sounds == 1, "offline sound test")
module:Dismiss()
values.toastStyle = "blizzard"
presence(45, true)
accounts[45].gameAccountInfo.classFilename, accounts[45].gameAccountInfo.classID = nil, 8
flush()
check(card.shown and sounds == 2 and frames == allocated, "Classic live toast and frame reuse")
check(card.detail.text == "|cff3fc7ebSelya|r  ·  World of Warcraft", "Classic live character class color")
module:Clear()
check(not card.shown and card.title.text == "" and card.detail.text == "", "expired identity retained")

-- A passive sample or an incoming presence event must never retarget the
-- shared card's pending Quick Join placement or its live click.
BFL.IsClassic, BFL.IsMainline = false, true
BFL.L.ACTIVITY_DUNGEON, BFL.L.LFG_ACTIVITY = "Dungeon", "Dungeon Finder"
BFL.L.FRIEND_TAGS_BLIZZARD_TANK, BFL.L.FRIEND_TAGS_BLIZZARD_HEALER = "Tank", "Healer"
values.toastPosition, values.toastX, values.toastY = "custom", 0.25, 0.5
values.toastQuickJoinWidth, values.toastQuickJoinHeight, values.toastQuickJoinScale = 400, 90, 125
values.toastQuickJoinPosition, values.toastQuickJoinX, values.toastQuickJoinY = "custom", 0.75, 0.25
values.toastQuickJoinShowIcon, values.toastQuickJoinDuration = false, 9
values.toastSoundQuickJoin, values.toastSoundOnline, values.toastSoundOffline = "default", "off", "off"
local opened, applied = 0, 0
module.quickJoin = {
	Due = function() return now end, Displayed = noop,
	Format = function() return "Mira", "Dungeon", { quickJoin = true, activity = "Dungeon" } end,
	Open = function() opened = opened + 1 end,
}
local function edit() module:Preview("quickJoin", function() applied = applied + 1 end) end
local function click(label) buttons[label].scripts.OnClick(buttons[label]) end
function card:GetCenter() return 512, 432 end
local sample = module:CreateToastSample(UIParent)
edit()
check(card.controls.shown and not card.quickJoin and card.point[4] == 768 and card.point[5] == 144,
	"Quick Join editor must use its own scaled coordinates without enabling the live click")
card.scripts.OnClick(card)
click(RESET)
click(CANCEL)
check(values.toastQuickJoinPosition == "custom" and applied == 0 and not card.shown, "cancel changed Quick Join placement")
edit()
click(RESET)
module:UpdateToastSample(sample, false)
click(APPLY)
check(values.toastQuickJoinPosition == "chat" and values.toastPosition == "custom" and applied == 1,
	"presence sample redirected Quick Join reset")
edit()
check(card.point[1] == "BOTTOMLEFT", "Quick Join ignored chat placement")
click(RESET)
card.scripts.OnDragStart(card)
card.scripts.OnDragStop(card)
module:UpdateToastSample(sample, true)
click(APPLY)
check(values.toastQuickJoinPosition == "custom" and values.toastQuickJoinX == 0.5 and values.toastQuickJoinY == 0.75
	and values.toastX == 0.25 and values.toastY == 0.5 and applied == 2 and opened == 0 and sounds == 2,
	"Quick Join placement wrote through to presence or triggered a live action")
allocated = frames
module:QueueQuickJoin({ at = now, guid = "group" })
presence(46, true)
module:UpdateToastSample(sample, true)
check(card.quickJoin and card.width == 400 and card.height == 90 and card.scale == 1.25 and not card.icon.shown
	and card.remaining == 9 and sounds == 3 and sample.width == 340, "live Quick Join inherited presence settings")
card.scripts.OnClick(card)
local width, height, scale = module:UpdateToastSample(sample, "quickJoin")
check(width == 400 and height == 90 and scale == 1.25 and not sample.icon.shown, "Quick Join sample used presence style")
check(opened == 1 and card.shown and not card.quickJoin and card.width == 340 and card.height == 80 and card.scale == 1
	and card.icon.shown and card.remaining == 5 and card.point[4] == 320 and card.point[5] == 360 and sounds == 3,
	"queued presence inherited Quick Join settings")
values.toastSoundQuickJoin, values.toastSoundOnline, values.toastSoundOffline = "off", "default", "default"
module:Preview("quickJoin")
check(sounds == 3 and frames == allocated, "Quick Join preview inherited presence sound or allocated another frame")
module:Clear()

-- Check the actual card after the release build drops its English fallback.
BFL.ConfiguredLocale = "zhTW"
assert(loadfile(root .. "/Locales/zhTW.lua"))("BetterFriendlist", BFL)
BFL:FinalizeLocales()
values.toastSoundOnline, values.toastStyle = "off", "bfl"
for id = 60, 61 do
	if id == 61 then values.toastLine2 = "fmt:%game% · %activity%" end
	presence(id, true)
	local game = accounts[id].gameAccountInfo
	game.clientProgram, game.characterName, game.richPresence = "GRY", nil, "private lobby"
	flush()
	local expected = id == 61 and "魔獸兵團 · private lobby" or "魔獸兵團"
	check(card.shown and card.detail.text == expected, "activity should appear only on a custom line")
	module:Clear()
end
io.write(("PASS: Battle.net notifications (%d checks)\n"):format(count))
