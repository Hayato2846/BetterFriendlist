-- Exercise the XML callbacks with mutable lists, never live social APIs.
local root = arg[1] or "."
local names, blockID, removed, secret = { "A", "B" }, 7, {}, {}
local BFL = { L = { IGNORE_LIST_UNIGNORE = "Unignore", BUTTON_CANCEL = "Cancel" } }
function BFL:RegisterModule(key, value) self[key] = value; return value end
function BFL:GetModule(key) return self[key] end
function BFL:IsSecret(value) return value == secret end
BFL.StreamerMode = { GetRequestDisplayName = function() return "masked" end }
BFL.SetBNetBlocked = function(id, value) assert(value == false); removed[#removed + 1] = id end
local action = { SetEnabled = function(self, enabled) self.enabled = enabled end }
local panel = { UnignorePlayerButton = action }
local popup, label
local env = setmetatable({
	BetterFriendsFrame = { IgnoreListWindow = panel },
	PlaySound = function() end, SOUNDKIT = {}, StaticPopupDialogs = {},
	StaticPopup_Show = function(key, name) popup, label = key, name end,
	SQUELCH_TYPE_IGNORE = 1, SQUELCH_TYPE_BLOCK_INVITE = 2,
	BNGetNumBlocked = function() return 1 end,
	BNGetBlockedInfo = function() return blockID, "Sensitive#123" end,
	C_FriendList = {
		GetNumIgnores = function() return #names end,
		GetIgnoreName = function(i) return names[i] end,
		GetSelectedIgnore = function() return 1 end,
		SetSelectedIgnore = function() end,
		DelIgnoreByIndex = function(i) removed[#removed + 1] = names[i] end,
	},
}, { __index = _G })
assert(loadfile(root .. "/Modules/IgnoreList.lua", "t", env))("BetterFriendlist", BFL)
local list = BFL.IgnoreList
do
	local function Button()
		return { SetShown = function(self, value) self.shown = value end }
	end
	local gil, eqol = Button(), Button()
	local integrations = { GlobalIgnoreListButton = gil, EnhanceQoLIgnoreButton = eqol }
	local loaded, menu = false
	env._G = env
	env.IsAddOnLoaded = function() return loaded end
	env.EnhanceQoL = { db = {} }
	BFL.L.IGNORE_LIST_GLOBAL_IGNORE_LIST, BFL.L.IGNORE_LIST_ENHANCEQOL_IGNORE = "GIL", "EQOL"
	BFL.OpenSimpleContextMenu = function(owner, _, items) assert(owner == gil); menu = items end
	list:UpdateIntegrations(integrations)
	assert(not gil.shown and not eqol.shown)
	loaded = true
	list:UpdateIntegrations(integrations)
	assert(gil.shown and not eqol.shown and not gil.bflMultiple)
	env.EnhanceQoL.db.enableIgnore = true
	list:UpdateIntegrations(integrations)
	assert(gil.shown and not eqol.shown and gil.bflMultiple)
	env.BetterIgnoreList_ToggleGIL(gil)
	assert(#menu == 2 and menu[1].text == "GIL" and menu[2].text == "EQOL")
	env.GIL, env.EQOLIgnoreFrame = Button(), Button()
	env.GIL.IsShown, env.EQOLIgnoreFrame.IsShown = function() return false end, function() return false end
	menu[1].func()
	assert(env.GIL.shown and not env.EQOLIgnoreFrame.shown)
	menu[2].func()
	assert(env.EQOLIgnoreFrame.shown)
	loaded = false
	list:UpdateIntegrations(integrations)
	assert(not gil.shown and eqol.shown and not gil.bflMultiple)
end
local function row(kind, index)
	local button = { name = { SetText = function(self, text) self.text = text end },
		SetScript = function(self, key, callback) self[key] = callback end,
		RegisterForClicks = function() end, LockHighlight = function() end, UnlockHighlight = function() end }
	list:InitButton(button, { squelchType = kind, index = index })
	return button
end
list:Update()
assert(not action.enabled and not list:GetSelected(), "An entry was silently selected")
local first, second = row(1, 1), row(1, 2)
first:OnClick("LeftButton")
assert(action.enabled)
second:OnClick("RightButton")
list:Unignore()
assert(not popup and #removed == 0 and not action.enabled, "Right click retained a different action target")
second:OnClick("LeftButton")
list:Unignore()
assert(popup and label == "B" and #removed == 0)
names[1], names[2] = names[2], names[1]
env.StaticPopupDialogs[popup].OnAccept()
assert(#removed == 0, "Sorted row removed another identity")
second:OnClick("LeftButton")
assert(not action.enabled, "Stale button selected new identity")
local current = row(1, 1)
current:OnClick("LeftButton")
list:Unignore()
list:Update()
env.StaticPopupDialogs[popup].OnAccept()
assert(#removed == 0, "Refresh kept a stale confirmation")
current:OnClick("LeftButton")
list:Unignore()
env.StaticPopupDialogs[popup].OnAccept()
assert(removed[1] == "B" and not action.enabled)
local blocked = row(2, 1)
blocked:OnClick("LeftButton")
list:Unignore()
assert(label == "masked" and blocked.name.text == label)
blockID = secret
env.StaticPopupDialogs[popup].OnAccept()
assert(#removed == 1, "Secret block ID dispatched an action")
blockID = 7
blocked:OnClick("LeftButton")
list:Unignore()
env.StaticPopupDialogs[popup].OnAccept()
assert(#removed == 2 and removed[2] == 7)
io.write("[OK] Ignore selection, reordering, refresh, masking and native targets\n")
