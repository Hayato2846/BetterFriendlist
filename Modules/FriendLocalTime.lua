local _, BFL = ...
local Clock = BFL:RegisterModule("FriendLocalTime", {})

function Clock:IsEnabled()
	local db = BFL:GetModule("DB")
	return db ~= nil and db:Get("showFriendLocalTime", false) == true
end

function Clock:SetEnabled(enabled)
	local db = BFL:GetModule("DB")
	db:Set("showFriendLocalTime", enabled)
	if not enabled then
		if BFL.HideFriendClockTooltip then BFL:HideFriendClockTooltip() end
		local dialogs = BFL:GetModule("Dialogs")
		if dialogs then dialogs:HideFriendLocalTime() end
	end
end

function Clock:GetTimestamp()
	return GetServerTime and GetServerTime() or time()
end

function Clock:GetLocalOffset(timestamp)
	local utc = date("!*t", timestamp)
	local own = date("*t", timestamp)
	-- Compare the calendar dates so offsets across midnight keep their sign.
	local utcDay = utc.year * 10000 + utc.month * 100 + utc.day
	local ownDay = own.year * 10000 + own.month * 100 + own.day
	local days = ownDay < utcDay and -1 or (ownDay > utcDay and 1 or 0)
	return days * 1440 + (own.hour - utc.hour) * 60 + own.min - utc.min
end

local function Trim(text)
	return text:match("^%s*(.-)%s*$")
end

local function ParseMinutes(text)
	local sign, hours, minutes = text:match("^([+-])(%d%d?):(%d%d)$")
	if not hours or tonumber(minutes) >= 60 then return nil end
	return (tonumber(hours) * 60 + tonumber(minutes)) * (sign == "-" and -1 or 1)
end

function Clock:GetOffsetFromDifference(text, localOffset)
	text = Trim(text)
	if text == "" then return nil, true end
	local difference = ParseMinutes(text)
	local minutes = difference and localOffset + difference
	if minutes and minutes >= -720 and minutes <= 840 then return minutes, true end
	return nil, false
end

function Clock:GetFixedOffset(text)
	text = Trim(text):upper()
	if text == "UTC" or text == "Z" then return 0 end
	local minutes = ParseMinutes((text:gsub("^UTC%s*", "")))
	if minutes and minutes >= -720 and minutes <= 840 then return minutes end
end

function Clock:FormatDifference(offset)
	local magnitude = math.abs(offset)
	return string.format("%s%02d:%02d", offset < 0 and "-" or "+", math.floor(magnitude / 60), magnitude % 60)
end

function Clock:FormatTime(timestamp, offset)
	local minutes = (math.floor(timestamp / 60) + offset) % 1440
	return string.format("%02d:%02d", math.floor(minutes / 60), minutes % 60)
end

function Clock:GetKey(uid)
	if BFL:IsSecret(uid) or type(uid) ~= "string" then return end
	local identity = BFL:GetModule("ContactIdentity")
	local battleTag = uid:match("^bnet_([^#%s]+#%d+)$")
	if battleTag then return identity:NormalizeLookupKey(identity:GetContactKeyFromBattleTag(battleTag)) end
	local name = uid:match("^wow_(.+)$")
	if name then return identity:NormalizeLookupKey(identity:GetContactKeyFromPlayerName(name)) end
	if BFL.IsForever and uid:match("^bnet_%d+$") then
		local db = BFL:GetModule("DB")
		return db and db:GetNicknameKey(uid)
	end
end

function Clock:GetFriendKey(friend)
	local friends = BFL:GetModule("FriendsList")
	if not friends or not friends:IsReadableInviteRecord(friend) then return end
	local uid = friends:GetReadableInviteField(friend, "uid")
	if uid then return self:GetKey(uid) end
	local kind = friends:GetReadableInviteField(friend, "type")
	if kind == "bnet" then
		local tag = friends:GetReadableInviteField(friend, "battleTag")
		if type(tag) == "string" then return self:GetKey("bnet_" .. tag) end
		local accountID = friends:GetReadableInviteField(friend, "bnetAccountID")
		if type(accountID) == "number" then return self:GetKey("bnet_" .. accountID) end
	elseif kind == "wow" then
		local name = friends:GetReadableInviteField(friend, "name")
		if type(name) == "string" then return self:GetKey("wow_" .. name) end
	end
end

function Clock:GetEntry(key)
	if BFL:IsSecret(key) or type(key) ~= "string" then return nil end
	local db = BFL:GetModule("DB")
	local zones = db and db:Get("friendTimeZones")
	local entry = type(zones) == "table" and zones[key]
	if db and db:IsValidFriendTimeEntry(entry) then return entry end
end

function Clock:SetEntry(key, entry)
	if BFL:IsSecret(key) or type(key) ~= "string" or key == "" then return false end
	local db = BFL:GetModule("DB")
	if entry ~= nil and not db:IsValidFriendTimeEntry(entry) then return false end
	local zones = db:Get("friendTimeZones", {})
	zones[key] = entry
	db:Set("friendTimeZones", zones)
	return true
end

function Clock:GetTimeZones()
	local zones = BFL:GetModule("TimeZones")
	if not zones and BFL:LoadOnDemandAddOn("BetterFriendlist_TimeZones") then
		zones = BFL:GetModule("TimeZones")
	end
	return zones
end

function Clock:ResolveOffset(entry, timestamp)
	if not entry then return nil end
	if entry.kind == "offset" then return entry.minutes end
	local zones = self:GetTimeZones()
	return zones and zones:GetOffset(entry.id, timestamp)
end

function Clock:DescribeEntry(entry)
	if entry.kind == "zone" then
		local zones = self:GetTimeZones()
		local name = zones and zones:GetName(entry.id) or entry.id
		return BFL.L.FRIEND_TIME_ZONE_DETAIL:format(name)
	end
	return BFL.L.FRIEND_TIME_FIXED_DETAIL:format(self:FormatDifference(entry.minutes))
end

function Clock:FormatFriendTime(timestamp, offset, localOffset)
	local day = math.floor((timestamp + offset * 60) / 86400)
	local ownDay = math.floor((timestamp + localOffset * 60) / 86400)
	local clockText = self:FormatTime(timestamp, offset)
	if day == ownDay then return clockText end
	local label = day == ownDay - 1 and BFL.L.FRIEND_TIME_YESTERDAY
		or day == ownDay + 1 and BFL.L.FRIEND_TIME_TOMORROW
		or date("!%x", timestamp + offset * 60)
	return clockText .. " (" .. label .. ")"
end

function Clock:GetTooltipText(key)
	if not self:IsEnabled() then return end
	if BFL.StreamerMode and BFL.StreamerMode:IsActive() then return end
	local entry = self:GetEntry(key)
	if not entry then return end
	local now = self:GetTimestamp()
	local offset = self:ResolveOffset(entry, now)
	if not offset then return BFL.L.FRIEND_TIME_ZONE_UNAVAILABLE:format(entry.id) end
	return BFL.L.FRIEND_LOCAL_TIME_TOOLTIP:format(self:FormatFriendTime(now, offset, self:GetLocalOffset(now)))
end

local MONTHS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

local function CalendarTime(year, month, day, hour, minute, second)
	local monthLength = MONTHS[month]
	if not monthLength or year < 1 or hour > 23 or minute > 59 or second > 59 then return nil end
	local leap = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
	if month == 2 and leap then monthLength = 29 end
	if day < 1 or day > monthLength then return nil end
	local priorYear = year - 1
	local days = priorYear * 365 + math.floor(priorYear / 4) - math.floor(priorYear / 100)
		+ math.floor(priorYear / 400) - 719163 + day
	for index = 1, month - 1 do days = days + MONTHS[index] end
	if leap and month > 2 then days = days + 1 end
	return days * 86400 + hour * 3600 + minute * 60 + second
end

local function ReadAnnotation(tail)
	local zone, required, sawTag
	while tail ~= "" do
		local tag, remainder = tail:match("^%[([^%[%]]+)%](.*)$")
		if not tag then return nil, "invalid" end
		local critical = tag:sub(1, 1) == "!"
		if critical then tag = tag:sub(2) end
		if tag:find("=", 1, true) then
			local value = tag:match("^[a-z_][a-z%d_%-]*=([a-zA-Z0-9][a-zA-Z0-9%-]*)$")
			if not value or value:sub(-1) == "-" or value:find("--", 1, true) then return nil, "invalid" end
			if critical then return nil, "unsupported" end
			sawTag = true
		elseif zone or sawTag or tag == "" then
			return nil, "invalid"
		else
			zone, required = tag, critical
		end
		tail = remainder
	end
	return zone, nil, required
end

local function OffsetEntry(minutes)
	if minutes and minutes >= -720 and minutes <= 840 then
		return { kind = "offset", minutes = minutes }
	end
end

-- Returns a draft, or an error with explicit choices if the pasted offset and zone disagree.
function Clock:ParseTimestamp(text)
	local year, month, day, hour, minute, second, tail =
		Trim(text):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)[Tt](%d%d):(%d%d):(%d%d)(.*)$")
	if not tail then return nil, "invalid" end
	local localTime = CalendarTime(tonumber(year), tonumber(month), tonumber(day), tonumber(hour), tonumber(minute), tonumber(second))
	if not localTime then return nil, "invalid" end
	if tail:sub(1, 1) == "." then tail = tail:match("^%.%d+(.+)$") end
	if not tail then return nil, "invalid" end
	local mark, annotation = tail:match("^([Zz])(.*)$")
	if not mark then mark, annotation = tail:match("^([+-]%d%d:%d%d)(.*)$") end
	if not mark then return nil, "invalid" end
	local unknown = mark:lower() == "z" or mark == "-00:00"
	local offset = unknown and 0 or ParseMinutes(mark)
	if not offset or math.abs(offset) >= 1440 then return nil, "invalid" end
	local zone, problem, critical = ReadAnnotation(annotation)
	if problem then return nil, problem end

	local fixed = not unknown and OffsetEntry(offset) or nil
	if not zone then
		if fixed then return fixed end
		return nil, unknown and "missingOffset" or "offsetRange"
	end

	local annotationOffset = zone:match("^[+-]%d%d:%d%d$") and OffsetEntry(ParseMinutes(zone))
	if annotationOffset then
		if fixed and fixed.minutes == annotationOffset.minutes then return fixed end
		if not fixed then return nil, "invalid" end
		return nil, "conflict", { zone = annotationOffset, fixed = fixed }
	end
	local zones = self:GetTimeZones()
	local id = zones and zones:ResolveID(zone)
	if not id then
		return nil, "unknownZone", not critical and fixed and { fixed = fixed } or nil
	end
	local entry = { kind = "zone", id = id }
	if unknown then return entry end
	local expected = zones:GetOffset(id, localTime - offset * 60)
	if expected == offset then return entry end
	if not expected then return nil, "outsideZoneData", { zone = entry, fixed = fixed } end
	return nil, "conflict", { zone = entry, fixed = fixed, expected = expected }
end

function Clock:FormatTimestamp(entry, timestamp)
	local offset = self:ResolveOffset(entry, timestamp)
	if not offset then return nil end
	local localTime = date("!%Y-%m-%dT%H:%M:%S", timestamp + offset * 60)
	local suffix = entry.kind == "zone" and ("[" .. entry.id .. "]") or ""
	return localTime .. self:FormatDifference(offset) .. suffix
end
