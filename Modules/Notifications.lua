-- Battle.net presence and the shared notification queue. Never change WoW preferences.
local _, BFL = ...
local Notifications = BFL:RegisterModule("Notifications", {})
local DB = BFL:GetModule("DB")
local online = { key = "toastOnline", event = "BN_FRIEND_ACCOUNT_ONLINE", cvar = "showToastOnline" }
local offline = { key = "toastOffline", event = "BN_FRIEND_ACCOUNT_OFFLINE", cvar = "showToastOffline" }
local types = { online, offline }
local current, queue, observer
local quietUntil = 0

local function Readable(value)
	if BFL:IsSecret(value) then error("restricted", 0) end
	return value
end

-- nil means unknown, never permission to show a second notification.
local function CheckListener(event)
	local frame = Readable(_G.BNToastFrame)
	if not frame or (issecrettable and Readable(issecrettable(frame)) ~= false) then return end
	if frame.IsForbidden and Readable(frame:IsForbidden()) ~= false then return end
	if frame.HasAccessConstraints and Readable(frame:HasAccessConstraints()) ~= false then return end
	if frame.IsProtected and Readable(frame:IsProtected()) ~= false then return end
	local aspect = Enum and Enum.ForbiddenAspect and Enum.ForbiddenAspect.EventRegistrations
	if aspect and (not frame.HasAnyForbiddenAspects or Readable(frame:HasAnyForbiddenAspects(aspect)) ~= false) then return end
	if not frame.RegisterEvent or not frame.UnregisterEvent then return end
	local registered = Readable(frame:IsEventRegistered(event))
	if type(registered) == "boolean" then return registered end
end

local function Registered(kind)
	local ok, registered = pcall(CheckListener, kind.event)
	if ok then return registered end
end

local function NativeEnabled(kind)
	local read = C_CVar and C_CVar.GetCVarBool or GetCVarBool
	local master, enabled = Readable(read("showToastWindow")), Readable(read(kind.cvar))
	if type(master) == "boolean" and type(enabled) == "boolean" then return master and enabled end
end

local function Mode(kind)
	local mode = DB:Get(kind.key)
	return (mode == "bfl" or mode == "off") and mode or "blizzard"
end

-- Return a listener we removed, or honor a later WoW enable when the user
-- explicitly hands this direction back. A missing listener alone is not proof.
local function Reconcile(kind, take, selected)
	local mode = Mode(kind)
	if mode == "blizzard" then
		if selected and kind.disabledFrame then kind.enableFrame = kind.disabledFrame end
		kind.disabledFrame = nil
		if not kind.removed and not kind.enableFrame then return true end
	else
		-- Re-selecting BFL or Off cancels a deferred enable, not ownership
		-- of a registration that BFL actually removed.
		kind.enableFrame = nil
	end
	if mode == "bfl" and not (C_BattleNet and C_BattleNet.GetAccountInfoByID) then return false end
	local registered = Registered(kind)
	if registered == nil then return false end
	local frame = _G.BNToastFrame
	if kind.removed ~= frame or registered then kind.removed = nil end
	if kind.disabledFrame ~= frame or registered then kind.disabledFrame = nil end
	if mode == "blizzard" then
		if kind.enableFrame ~= frame or registered then kind.enableFrame = nil end
		if not kind.removed and not kind.enableFrame then return true end
		local ok, enabled = pcall(NativeEnabled, kind)
		if not ok or enabled == nil then return false end
		if enabled then
			if InCombatLockdown() then return false, true end
			pcall(frame.RegisterEvent, frame, kind.event)
			if Registered(kind) ~= true then return false end
		end
		kind.removed, kind.enableFrame = nil, nil
	elseif registered then
		if not take then return false end
		if InCombatLockdown() then return false, true end
		pcall(frame.UnregisterEvent, frame, kind.event)
		if Registered(kind) ~= false then
			kind.blocked = true
			return false
		end
		kind.removed = frame
	elseif not kind.managed and not kind.removed then
		-- VARIABLES_LOADED can leave this event unregistered. Remember only
		-- a confirmed disabled state, even if a later CVAR_UPDATE is missed.
		local ok, enabled = pcall(NativeEnabled, kind)
		if ok and enabled == false then kind.disabledFrame = frame end
	end
	kind.blocked = nil
	return true
end

local function Pause(kind)
	if not kind.paused then
		kind.paused = true
		if DEFAULT_CHAT_FRAME then
			local label = kind == online and BFL.L.NOTIF_ONLINE or BFL.L.NOTIF_OFFLINE
			DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00BetterFriendlist|r " .. label .. " - " .. BFL.L.NOTIF_PAUSED)
		end
	end
end

local function CanShow(kind)
	if Mode(kind) ~= "bfl" or kind.paused or kind.pending then return false end
	local registered = Registered(kind)
	if registered == false then return true end
	if registered then kind.removed, kind.disabledFrame = nil, nil end
	Pause(kind)
	return false
end

-- Resolve by session account ID at display time. A short-lived view avoids
-- replacing the friends window's cached name with a sanitized notification.
local function FormatAccount(entry)
	local friends = BFL:GetModule("FriendsList")
	local account = C_BattleNet.GetAccountInfoByID(entry.id)
	local function Field(record, key)
		return friends:GetReadableInviteField(record, key)
	end
	if Field(account, "bnetAccountID") ~= entry.id or Field(account, "isFriend") ~= true then return end
	local game = Field(account, "gameAccountInfo")
	local connected = entry.kind == online
	if Field(game, "isOnline") ~= connected then return end
	local tag = Field(account, "battleTag")
	local level = Field(account, "friendLevel")
	local showGame = connected and not BFL.ShouldHideGameActivity(account.friendLevel)
	local character = showGame and Field(game, "characterName") or nil
	local client = showGame and Field(game, "clientProgram") or nil
	if type(client) ~= "string" or client == "" then client = nil end
	local title = BFL.GetGameName(client)
	local activity = client and BFL.GetGameActivity(game)
	local isWoW = client == (BNET_CLIENT_WOW or "WoW")
	if not isWoW and (character == client or character == title) then character = nil end
	local className = isWoW and Field(game, "className") or nil
	-- Do not supply Real ID, notes, rich presence or the unfiltered record.
	local friend = {
		type = "bnet", bnetAccountID = entry.id, battleTag = tag, friendLevel = level,
		connected = connected, characterName = character, clientProgram = client, gameName = title,
		gameAccountInfo = { clientProgram = client, className = className },
		className = className,
	}
	if isWoW and character and character ~= "" and DB:Get("colorClassNames") ~= false then
		friend.classFilename, friend.classID = Field(game, "classFilename"), Field(game, "classID")
		if friend.classFilename or friend.classID or className then
			friend.classFile = BFL.ClassUtils:GetClassFileForFriend(friend)
		end
	end
	if BFL.IsForever and BFL.IsTitleFriend(friend) then
		-- Only an explicitly verified Title account may pass its game alias.
		friend.accountName = BFL.GetTitleFriendAccountName({
			friendLevel = level, accountName = Field(account, "accountName"),
		})
		if BFL.AreTitleFriendCustomNamesEnabled() then
			friend.titleCustomName = Readable(BFL.GetCustomTitleFriendName(entry.id))
		end
	end
	friends:UpdateSettingsCache()
	local view = setmetatable({ backgroundRoster = true, notificationActivity = activity or "" }, { __index = friends })
	local name = Readable(view:GetDisplayName(friend))
	if type(name) ~= "string" or name == "" then return end
	local gameName = title or ""
	local fields = {
		character = character, classFile = friend.classFile, game = gameName, activity = activity, clientProgram = client,
		subIcon = client and BFL.Compat.GetClientSubIcon(Field(game, "subIcon")),
	}
	if gameName ~= "" and name:find(gameName, 1, true) then gameName = "" end
	local detail = gameName
	if character and character ~= "" and not name:find(character, 1, true) then
		detail = character .. (gameName ~= "" and "  ·  " .. gameName or "")
	end
	return name, detail, fields
end

function Notifications:OnlineName(id)
	local name = FormatAccount({ id = id, kind = online })
	return name
end

local waitingForGroup
local function CancelTimer()
	if Notifications.timer then Notifications.timer:Cancel() end
	Notifications.timer, waitingForGroup = nil, nil
end

function Notifications:Clear()
	CancelTimer()
	current, queue = nil, nil
	self:HideToast()
end

-- A delayed group never holds up a presence change. Re-evaluate the threshold
-- after each display because showing one group can push the others back.
local function NextEntry(now)
	local best, wake
	local i = 1
	while i <= #queue do
		local entry = queue[i]
		if now - entry.at > 12 then
			table.remove(queue, i)
		elseif not entry.guid then
			return table.remove(queue, i)
		else
			local ok, due = pcall(Notifications.quickJoin.Due, entry)
			if not ok or not due or due > entry.at + 12 then
				table.remove(queue, i)
			else
				if due <= now then
					if not best or entry.priority > queue[best].priority then best = i end
				elseif not wake or due < wake then
					wake = due
				end
				i = i + 1
			end
		end
	end
	if best then return table.remove(queue, best) end
	return nil, wake
end

local function PresentNext()
	CancelTimer()
	if current or Notifications.editing then return end
	while queue and #queue > 0 do
		local now = GetTime()
		local entry, wake = NextEntry(now)
		if wake then
			Notifications:ScheduleNext(math.max(0.01, wake - now), true)
			return
		end
		if entry and (entry.guid or CanShow(entry.kind)) then
			local format = entry.guid and Notifications.quickJoin.Format or FormatAccount
			local ok, name, detail, fields = pcall(format, entry)
			if ok and name then
				Notifications:ShowToast(entry.kind ~= offline, name, detail, true, fields)
				current = entry
				if entry.guid then pcall(Notifications.quickJoin.Displayed, entry) end
				return
			end
		end
	end
	queue = nil
end

function Notifications:ScheduleNext(delay, group)
	CancelTimer()
	waitingForGroup = group
	self.timer = C_Timer.NewTimer(delay, PresentNext)
end

-- Replace a single activity before re-evaluating the shared queue. A nil
-- replacement means Blizzard kept it or the player is already grouped.
local function ReplaceQuickJoin(guid, entry)
	local removed = false
	if current and current.guid == guid then
		if entry and current.queueID == entry.queueID then return end
		current = nil
		Notifications:HideToast()
		removed = true
	elseif queue then
		for i, pending in ipairs(queue) do
			if pending.guid == guid then
				if entry and pending.queueID == entry.queueID then return end
				table.remove(queue, i)
				removed = true
				break
			end
		end
	end
	if not removed and not entry then return end
	if entry then
		queue = queue or {}
		if #queue >= 5 then table.remove(queue, 1) end
		table.insert(queue, entry)
	end
	if not current and (not Notifications.timer or waitingForGroup) then PresentNext() end
end

function Notifications:QueueQuickJoin(entry)
	if self.editing or GetTime() < quietUntil then return end
	ReplaceQuickJoin(entry.guid, entry)
end

function Notifications:RetireQuickJoin(guid)
	ReplaceQuickJoin(guid, nil)
end

function Notifications:OnQuickJoinClick()
	if not current or not current.guid then return end
	local entry = current
	self:Dismiss()
	self.quickJoin.Open(entry)
end

function Notifications:Dismiss()
	current = nil
	self:HideToast()
	PresentNext()
end

function Notifications:Receive(event, id, companion)
	local kind = event == online.event and online or offline
	if BFL:IsSecret(id) or BFL:IsSecret(companion) or type(id) ~= "number" or id <= 0 then return end
	if (companion and not BFL.IsClassic) or GetTime() < quietUntil or Notifications.editing then return end
	if current and current.id == id then
		if current.kind == kind then return end
		current = nil
		Notifications:HideToast()
	end
	queue = queue or {}
	for i = #queue, 1, -1 do
		if queue[i].id == id then
			if queue[i].kind == kind then return end
			table.remove(queue, i)
		end
	end
	if CanShow(kind) then
		if #queue >= 5 then table.remove(queue, 1) end
		table.insert(queue, { kind = kind, id = id, at = GetTime() })
	end
	-- Allow the native account snapshot to catch up with the presence event.
	if not current and (not self.timer or waitingForGroup) and #queue > 0 then
		self:ScheduleNext(0.25)
	end
end

local function OnEvent(_, event, ...)
	if event == online.event or event == offline.event then
		Notifications:Receive(event, ...)
	elseif event == "BN_CONNECTED" or event == "BN_DISCONNECTED" then
		Notifications:Clear()
		quietUntil = GetTime() + 5
	elseif event == "CVAR_UPDATE" then
		local key = ...
		if BFL:IsSecret(key) or type(key) ~= "string" then return end
		key = key:lower()
		if key == "showtoastwindow" or key == "showtoastonline" or key == "showtoastoffline" then
			-- A player re-enabling the native listener takes precedence.
			Notifications:ApplySettings(key)
		end
	else
		Notifications:ApplySettings("regen")
	end
end

-- Login/import apply both choices. A dropdown change authorizes only its
-- own direction. An unrelated refresh never reclaims a native listener.
function Notifications:ApplySettings(request)
	self:Clear()
	if self.quickJoin then self.quickJoin.Apply() end
	local active, pending, display = false, false, false
	for _, kind in ipairs(types) do
		local mode = Mode(kind)
		local changedByPlayer = request == "showtoastwindow" or request == kind.cvar:lower()
		local take = request == nil or request == true or request == kind.key
			or (kind.pending and not changedByPlayer)
		local ready, deferred = Reconcile(kind, take, request == kind.key)
		kind.pending = deferred
		if ready then
			kind.paused = nil
		elseif deferred then
			pending = true
		else
			Pause(kind)
			if mode ~= "blizzard" and not kind.removed and Registered(kind) == true then
				DB:Set(kind.key, "blizzard")
				mode = "blizzard"
			end
		end
		kind.managed = mode ~= "blizzard"
		active = active or kind.managed or kind.removed ~= nil or kind.enableFrame ~= nil
		display = display or mode == "bfl"
	end
	if observer then observer:UnregisterAllEvents() end
	if not active then return end
	if not observer then
		observer = CreateFrame("Frame")
		observer:SetScript("OnEvent", OnEvent)
	end
	observer:RegisterEvent("CVAR_UPDATE")
	if pending then observer:RegisterEvent("PLAYER_REGEN_ENABLED") end
	if display then
		-- Observe the opposite direction too, to invalidate stale queued cards.
		observer:RegisterEvent(online.event)
		observer:RegisterEvent(offline.event)
		observer:RegisterEvent("BN_CONNECTED")
		observer:RegisterEvent("BN_DISCONNECTED")
	end
end

function Notifications:CanSelect(key)
	if key == "toastQuickJoin" then return self.quickJoin and self.quickJoin.Available() or false end
	local kind = key == online.key and online or offline
	return not kind.blocked and Registered(kind) ~= nil and C_BattleNet and C_BattleNet.GetAccountInfoByID ~= nil
end

function Notifications:OnPlayerLogin()
	quietUntil = GetTime() + 5
	self:ApplySettings(true)
end
