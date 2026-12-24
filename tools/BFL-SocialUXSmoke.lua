-- Isolated social controls. No live requests, saved variables or client globals.
local root = assert(arg[1])
local checks = 0
local function Check(condition, message)
	checks = checks + 1
	assert(condition, message)
end
local function Read(file)
	local f = assert(io.open(root .. "/" .. file, "rb"))
	local s = f:read("*a"):gsub("\r\n", "\n")
	f:close()
	return s
end

local callbacks, modules, secret = {}, {}, {}
local BFL = {
	L = setmetatable({ RAID_ASSIST_REQUESTED = "requested %d", RAID_TOOLS_STATUS_PROMOTED = "confirmed %d" },
		{ __index = function(_, k) return k end }),
	RegisterModule = function(_, k, v) modules[k] = v; return v end,
	GetModule = function(_, k) return modules[k] end,
	RegisterEventCallback = function(_, k, fn) callbacks[k] = fn end,
	IsSecret = function(_, v) return v == secret end,
}
local rank, name, guid, role, combat, meter, leader, accepted, requests = 0, "Ada", "1", "TANK", false, false, true, false, 0
local timer, status
local function InCombat() return combat end
BFL.IsActionRestricted = InCombat
BFL.PromoteToAssistant = function(unit)
	Check(unit == "raid1", "only selected tank can be asked")
	requests = requests + 1
	return accepted
end
local function Widget()
	return {
		SetEnabled = function(self, v) self.enabled = v end,
		SetChecked = function(self, v) self.checked = v end,
		SetText = function(self, text) self.label = text end,
		Enable = function(self) self.enabled = true end,
		Disable = function(self) self.enabled = false end,
		SetFontObject = function() end,
	}
end
local balance, promote, join = Widget(), Widget(), Widget()
balance.Text = Widget()
modules.DB = { Get = function(_, key) return key == "raidToolsBalanceDps" end,
	Set = function() error("refresh changed saved preference") end }
local env = setmetatable({
	BFL = BFL, MAX_RAID_MEMBERS = 5, IsInRaid = function() return true end,
	UnitIsGroupLeader = function() return leader end,
	UnitGUID = function() return guid end, UnitGroupRolesAssigned = function() return role end,
	GetRaidRosterInfo = function(i) if i == 1 then return name, rank end end,
	mockFrame = { IsVisible = function() return true end, balanceDpsCheck = balance, promoteButton = promote },
	InCombatLockdown = InCombat, IsInGroup = function() return false end, JOIN_QUEUE = "join", SIGN_UP = "signup",
	C_Timer = { NewTimer = function(_, fn)
		timer = { fire = fn, Cancel = function(self) self.cancelled = true end }
		return timer
	end },
}, { __index = _G })
local raidCode = Read("BetterFriendlist_SocialViews/Modules/RaidTools.lua"):gsub("local toolsFrame = nil", "local toolsFrame = mockFrame")
assert(load(raidCode .. "\nRegisterRaidToolEvents()", "RaidTools", "t", env))("BetterFriendlist", BFL)
local raid = modules.RaidTools
raid:Initialize()
raid.UpdateStatusText = function(_, text) status = text end
raid.CanExecute = function() return true end
raid.HasMeterAddon = function() return meter end
raid:UpdateButtonStates()
Check(not balance.enabled and balance.checked and balance.Text.label == BFL.L.RAID_BALANCE_PAUSED, "pause retains preference")
meter = true
callbacks.ADDON_LOADED("Details")
Check(balance.enabled and balance.checked, "late meter availability")
leader = false
callbacks.GROUP_ROSTER_UPDATE()
Check(balance.enabled and balance.checked and not promote.enabled, "meter restored, permission missing")
raid:PromoteTanksToAssist()
Check(requests == 0, "requires leader")
leader, role = true, secret
callbacks.GROUP_ROSTER_UPDATE()
Check(promote.enabled, "permission returns on roster event")
combat = true
callbacks.PLAYER_REGEN_DISABLED()
Check(not promote.enabled, "combat restricts promotion without a click")
combat = false
callbacks.PLAYER_REGEN_ENABLED()
Check(promote.enabled, "permission returns")
raid:PromoteTanksToAssist()
Check(requests == 0, "skip private role")
role, name = "TANK", secret
raid:PromoteTanksToAssist()
Check(requests == 0, "skip private name")
name = "Ada"
raid:PromoteTanksToAssist()
Check(requests == 1 and status == BFL.L.RAID_ASSIST_REJECTED and not raid.pendingAssist, "rejection is not success")
accepted = true
raid:PromoteTanksToAssist()
raid:PromoteTanksToAssist()
callbacks.GROUP_ROSTER_UPDATE()
Check(status == "requested 1" and requests == 2, "one dispatch, rank unchanged")
guid, rank = "2", 1
callbacks.GROUP_ROSTER_UPDATE()
Check(status == "requested 1", "name alone cannot confirm")
guid = "1"
callbacks.GROUP_ROSTER_UPDATE()
Check(status == "confirmed 1" and timer.cancelled and not raid.pendingAssist, "same GUID and new rank confirm")
rank = 0
raid:PromoteTanksToAssist()
timer.fire()
Check(status == BFL.L.RAID_ASSIST_UNCONFIRMED and not raid.pendingAssist, "unconfirmed on expiry")
raid:PromoteTanksToAssist()
raid:ClearPendingAssist()
Check(timer.cancelled and not raid.pendingAssist, "closing cancels")
local q = { selectedGUID = "sample", GetGroupInfo = function() return {} end }
env.QuickJoin = q
env.BetterFriendsFrame = { QuickJoinFrame = { IsVisible = function() return true end, ContentInset = { JoinQueueButton = join } } }
local function Method(file, name)
	local code = Read(file)
	local start = assert(code:find("function QuickJoin:" .. name .. "(", 1, true))
	local stop = assert(code:find("\nend\n", start, true))
	assert(load(code:sub(start, stop + 3), name, "t", env))()
end
Method("BetterFriendlist_SocialViews/QuickJoinWindow.lua", "UpdateJoinButtonState")
Method("Modules/QuickJoin.lua", "RegisterEvents")
q:RegisterEvents()
for _, modern in ipairs({ false, true }) do
	local button = modern and Widget() or join
	BFL.FriendsUI = { IsModernActive = function() return modern end, GetSelectedSection = function() return "quick_join" end,
		root = { BottomActionBar = { AddFriendButton = button } } }
	combat = true
	callbacks.PLAYER_REGEN_DISABLED()
	Check(not button.enabled and button.tooltip == BFL.L.MENU_COMBAT_LOCKED and button.label == button.tooltip, "combat explained")
	combat = false
	callbacks.PLAYER_REGEN_ENABLED()
	Check(button.enabled and not button.tooltip and button.label == "join", "no automatic join")
	q.selectedGUID = nil
	callbacks.PLAYER_REGEN_ENABLED()
	Check(not button.enabled, "stale selection rejected")
	q.selectedGUID = "sample"
end
do
	local tab, cancelled, refreshed = 2, 0, {}
	local box = { text = "test" }
	env.BetterFriendsFrame.FriendsTabHeader = { SearchBox = box }
	env.PanelTemplates_GetSelectedTab = function() return tab end
	env.ScrollBoxConstants = { DiscardScrollPosition = "start" }
	env.CancelSearchDebounceTimer = function() cancelled = cancelled + 1 end
	env.SetSearchBoxTextSilently = function(widget, text) widget.text = text end
	env.wipe = function(t) for k in pairs(t) do t[k] = nil end end
	local function ClearText(self, text, defer)
		Check(text == "" and defer, "refresh once after clearing search and filters")
		self.text = text
	end
	modules.RecentAllies = { selectedFilters = { dungeon = true }, text = "allies", SetSearchText = ClearText,
		Refresh = function(_, _, scroll) refreshed.allies = scroll end }
	modules.RAF = { text = "raf", SetSearchText = ClearText, RefreshRecruitList = function() refreshed.raf = true end }
	local method = assert(Read("BetterFriendlist.lua"):match("(function BFL:ClearSocialViewSearch.-\nend)"))
	assert(load(method, "@reset search", "t", env))()
	BFL:ClearSocialViewSearch(3)
	tab = 1
	BFL:ClearSocialViewSearch(1)
	Check(box.text == "test" and cancelled == 0 and not next(refreshed), "stale and foreign buttons ignored")
	tab = 2
	BFL:ClearSocialViewSearch(2)
	Check(cancelled == 1 and box.text == "" and not next(modules.RecentAllies.selectedFilters)
		and refreshed.allies == "start" and modules.RAF.text == "raf", "only allies reset, stale timer stopped")
	tab = 3
	modules.RecentAllies.text = "other"
	BFL:ClearSocialViewSearch(3)
	Check(cancelled == 2 and refreshed.raf and modules.RAF.text == "" and modules.RecentAllies.text == "other", "only RAF reset")
end
io.write("[OK] Social UX " .. checks .. " checks\n")
