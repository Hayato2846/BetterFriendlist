local _, namespace = ...
-- The interaction namespace normally forwards writes to BFL. Keep the payload private.
local BFL, data = namespace.BFL, rawget(namespace, "timeZoneData")
rawset(namespace, "timeZoneData", nil)
local Zones = BFL:RegisterModule("TimeZones", { version = data.version, first = data.first, last = data.last })
local index, searchTerms, cityIDs, activeOffsets

-- Ordinary tooltips and fixed UTC offsets never need the IANA tables.
local function ExpandData()
	local ids, keys, links, rules = {}, {}, {}, {}
	for id, rule in data.packedIDs:gmatch("([^ \n]+) (%d+)") do
		ids[id] = tonumber(rule)
		keys[#keys + 1] = id
	end
	for alias, row in data.packedLinks:gmatch("([^ \n]+) (%d+)") do
		links[alias] = keys[tonumber(row)]
	end
	for rule in data.packedRules:gmatch("[^\n]+") do rules[#rules + 1] = rule end
	data.ids, data.links, data.rules = ids, links, rules
	data.packedIDs, data.packedLinks, data.packedRules = nil, nil, nil
	activeOffsets = {}
end

-- Each pair of printable base-64 digits selects a ten-digit delta in seconds
-- followed by a signed four-character UTC offset in minutes.
local function DecodeRule(encoded)
	local separator = encoded:find(":", 1, true)
	local rule = { tonumber(encoded:sub(1, separator - 1)) }
	local elapsed = 0
	for pos = separator + 1, #encoded, 2 do
		local high, low = encoded:byte(pos, pos + 1)
		local start = 14 * ((high - 48) * 64 + low - 48)
		elapsed = elapsed + tonumber(data.dictionary:sub(start + 1, start + 10))
		rule[#rule + 1] = elapsed
		rule[#rule + 1] = tonumber(data.dictionary:sub(start + 11, start + 14))
	end
	return rule
end

local function Normalize(text)
	local folded = text:lower()
	if text:find("[\128-\255]") then
		if BFL.IntlCompat then folded = BFL.IntlCompat.NormalizeForSearch(text) end
		if BFL.StripAccents then folded = BFL:StripAccents(folded) end
	end
	return folded:gsub("[/_%-]+", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
end

local function GetIndex()
	if not index then
		index = {}
		for id in pairs(data.ids) do index[id:lower()] = id end
		for alias, id in pairs(data.links) do index[alias:lower()] = id end
	end
	return index
end

function Zones:ResolveID(id)
	if not data.ids then ExpandData() end
	return GetIndex()[id:lower()]
end

function Zones:GetName(id)
	if not data.ids then ExpandData() end
	if not data.ids[id] then id = self:ResolveID(id) or id end
	if id == "Etc/UTC" then return "UTC" end
	return id:match("([^/]+)$"):gsub("_", " ")
end

function Zones:GetOffset(id, timestamp)
	if timestamp < data.first or timestamp >= data.last then return nil end
	if not data.ids then ExpandData() end
	id = data.ids[id] and id or self:ResolveID(id)
	local ruleIndex = id and data.ids[id]
	if not ruleIndex then return nil end
	local cached = activeOffsets[ruleIndex]
	if cached and timestamp >= cached.first and timestamp < cached.last then return cached.minutes end

	local rule = data.rules[ruleIndex]
	if type(rule) == "string" then
		rule = DecodeRule(rule)
		data.rules[ruleIndex] = rule
	end
	local elapsed = timestamp - data.first
	local low, high = 1, (#rule - 1) / 2
	while low <= high do
		local middle = math.floor((low + high) / 2)
		if rule[middle * 2] <= elapsed then low = middle + 1 else high = middle - 1 end
	end
	local offset = rule[high * 2 + 1]
	local first = high == 0 and data.first or data.first + rule[high * 2]
	local nextTransition = rule[low * 2]
	activeOffsets[ruleIndex] = { first = first, last = nextTransition and data.first + nextTransition or data.last, minutes = offset }
	return offset
end

local function SortByCity(a, b)
	local nameA, nameB = Zones:GetName(a), Zones:GetName(b)
	if nameA ~= nameB then return nameA < nameB end
	return a < b
end

local function GetCityIDs()
	if not cityIDs then
		local geographicAreas = {
			Africa = true, America = true, Antarctica = true, Arctic = true, Asia = true,
			Atlantic = true, Australia = true, Europe = true, Indian = true, Pacific = true,
		}
		cityIDs = {}
		for id in pairs(data.ids) do
			local area = id:match("^([^/]+)/")
			if geographicAreas[area] then cityIDs[#cityIDs + 1] = id end
		end
		table.sort(cityIDs, SortByCity)
	end
	return cityIDs
end

local function GetSearchTerms()
	if searchTerms then return searchTerms end
	searchTerms = {}
	local function Add(text, id, alias)
		searchTerms[#searchTerms + 1] = { key = Normalize(text), id = id, alias = alias }
	end
	for id in pairs(data.ids) do
		Add(id, id)
		Add(Zones:GetName(id), id)
	end
	for alias, id in pairs(data.links) do
		local name = alias:match("([^/]+)$"):gsub("_", " ")
		Add(alias, id, name)
	end
	-- Common city spellings that differ from IANA's identifiers or aliases.
	local cityAliases = {
		["Bombay"] = "Asia/Kolkata", ["Calcutta"] = "Asia/Kolkata",
		["Beijing"] = "Asia/Shanghai", ["Peking"] = "Asia/Shanghai",
		["Kiev"] = "Europe/Kyiv", ["Munich"] = "Europe/Berlin", ["München"] = "Europe/Berlin",
		["Muenchen"] = "Europe/Berlin", ["New Delhi"] = "Asia/Kolkata", ["NYC"] = "America/New_York",
		["Roma"] = "Europe/Rome", ["Rom"] = "Europe/Rome", ["Wien"] = "Europe/Vienna",
		["Londres"] = "Europe/London", ["Londra"] = "Europe/London", ["Londyn"] = "Europe/London",
		["Nueva York"] = "America/New_York", ["Nova York"] = "America/New_York",
		["Pékin"] = "Asia/Shanghai", ["Pekín"] = "Asia/Shanghai", ["Pequim"] = "Asia/Shanghai",
		["Ciudad de México"] = "America/Mexico_City", ["Ciudad de Mexico"] = "America/Mexico_City",
		["Tokio"] = "Asia/Tokyo", ["Tóquio"] = "Asia/Tokyo", ["Moscou"] = "Europe/Moscow",
		["Moscú"] = "Europe/Moscow", ["Mosca"] = "Europe/Moscow", ["Москва"] = "Europe/Moscow",
		["Лондон"] = "Europe/London", ["Нью-Йорк"] = "America/New_York", ["Токио"] = "Asia/Tokyo",
		["лондон"] = "Europe/London", ["нью-йорк"] = "America/New_York", ["токио"] = "Asia/Tokyo",
		["москва"] = "Europe/Moscow",
		["伦敦"] = "Europe/London", ["倫敦"] = "Europe/London", ["런던"] = "Europe/London",
		["纽约"] = "America/New_York", ["紐約"] = "America/New_York", ["뉴욕"] = "America/New_York",
		["东京"] = "Asia/Tokyo", ["東京"] = "Asia/Tokyo", ["도쿄"] = "Asia/Tokyo",
		["北京"] = "Asia/Shanghai", ["베이징"] = "Asia/Shanghai", ["首尔"] = "Asia/Seoul",
		["首爾"] = "Asia/Seoul", ["서울"] = "Asia/Seoul",
		["臺北"] = "Asia/Taipei", ["台北"] = "Asia/Taipei",
	}
	for alias, id in pairs(cityAliases) do Add(alias, id, alias) end
	return searchTerms
end

function Zones:Search(text)
	if not data.ids then ExpandData() end
	local query = Normalize(text)
	if query == "" then return GetCityIDs() end
	local matches, labels = {}, {}
	for _, term in ipairs(GetSearchTerms()) do
		local at = term.key:find(query, 1, true)
		if at then
			local score = term.key == query and 0 or at == 1 and 1 or term.key:sub(at - 1, at - 1) == " " and 2 or 3
			if term.alias and score > 0 then score = score + 3 end
			local old = matches[term.id]
			if not old or score < old or (score == old and labels[term.id] and
				(not term.alias or term.alias < labels[term.id])) then
				matches[term.id] = score
				labels[term.id] = term.alias
			end
		end
	end
	local results = {}
	for id in pairs(matches) do results[#results + 1] = id end
	table.sort(results, function(a, b)
		if matches[a] ~= matches[b] then return matches[a] < matches[b] end
		return SortByCity(a, b)
	end)
	return results, labels
end
