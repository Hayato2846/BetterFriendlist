local _, BFL = ...

local Packs = BFL:RegisterModule("ClassIconPacks", {})
local ADDON = "JiberishIcons"
local DEFAULT = "blizzard"
local PREFIX = "jiberish:"
local SETTING = "tableClassIconStyle"

local function GetProvider(kind)
	if not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(ADDON)) then return end
	local engine = _G.JiberishIcons
	local provider = type(engine) == "table" and engine[1]
	if type(provider) ~= "table" or type(provider.GetIdentityIcon) ~= "function" then return end
	local merged = provider.mergedStylePacks
	local group = type(merged) == "table" and merged[kind or "class"]
	if type(group) == "table" and type(group.styles) == "table" then return provider, group end
end

local function GetStylePath(group, id, style)
	if type(id) ~= "string" or type(style) ~= "table" or type(style.name) ~= "string" or style.name == "" then return end
	local path = style.path or group.path
	if type(path) == "string" and path ~= "" then return path .. id end
end

local function FindStyle(selection)
	local id = type(selection) == "string" and selection:match("^" .. PREFIX .. "(.+)$")
	if not id then return end
	local provider, group = GetProvider()
	if not group then return end
	local path = GetStylePath(group, id, group.styles[id])
	if path then return provider, id, path end
end

function Packs:HasChoices()
	local _, group = GetProvider()
	if group then
		for id, style in pairs(group.styles) do
			if GetStylePath(group, id, style) then return true end
		end
	end
	return false
end

function Packs:GetChoices()
	local labels, order = { [DEFAULT] = BFL.L.SETTINGS_THEME_BLIZZARD }, {}
	local _, group = GetProvider()
	if group then
		for id, style in pairs(group.styles) do
			if GetStylePath(group, id, style) then
				local key = PREFIX .. id
				labels[key] = "Jiberish - " .. style.name
				order[#order + 1] = key
			end
		end
	end
	table.sort(order, function(a, b)
		return labels[a] == labels[b] and a < b or labels[a] < labels[b]
	end)
	table.insert(order, 1, DEFAULT)
	return labels, order
end

local function GetConfiguredStyle(settings)
	local db = settings or BFL:GetModule("DB")
	return db and db:Get(SETTING, DEFAULT) or DEFAULT
end

function Packs:GetSelection()
	local style = GetConfiguredStyle()
	return FindStyle(style) and style or DEFAULT
end

function Packs:Refresh()
	local editor = BFL:GetModule("KnownCharacterEditor")
	if editor then editor:Refresh() end
	local model = BFL:GetModule("TableView")
	if model and model:IsActive() then
		model:Refresh("friends")
		model:Refresh("recent_allies")
	end
	local who = BFL:GetModule("WhoFrame")
	if who then who:Update(true) end
	local guild = BFL:GetModule("GuildFrame")
	if guild then guild:RefreshClassIcons() end
	local raid = BFL:GetModule("RaidFrame")
	if raid then raid:RefreshClassIcons() end
	local broker = BFL:GetModule("Broker")
	if broker then broker:RefreshTooltip() end
	local guildBroker = BFL:GetModule("GuildBroker")
	if guildBroker then guildBroker:RefreshTooltip() end
	local review = BFL:GetModule("LegacySettingsReview")
	if review then review:QueueSample() end
end

function Packs:SetSelection(style)
	if style ~= DEFAULT and not FindStyle(style) then return end
	BFL:GetModule("DB"):Set(SETTING, style)
	self:Refresh()
end

function Packs:Initialize()
	BFL:RegisterEventCallback("ADDON_LOADED", function(name)
		if name ~= ADDON then return end
		-- Let the pack finish merging its styles before refreshing open views.
		C_Timer.After(0, function()
			if not self:HasChoices() then return end
			self:Refresh()
			local review = BFL:GetModule("LegacySettingsReview")
			if review then review:UpdateAvailability() end
			local editor = BFL:GetModule("TableSettings")
			if editor then editor:RequestRefresh() end
		end)
	end)
end

-- Jiberish keeps class and spec artwork in separate sheets. Prefer its
-- matching spec set, or the bundled specialization sheet for class-only packs.
local function FindSpecStyle(selection)
	local provider, classID = FindStyle(selection)
	if not provider then return end
	local _, group = GetProvider("spec")
	if not group then return end
	local id = group.styles[classID] and classID or "fabledspecializations"
	local path = GetStylePath(group, id, group.styles[id])
	if path then return provider, id, path end
end

local function GetIcon(classFile, settings, specID)
	if type(classFile) ~= "string" or BFL:IsSecret(classFile) then return end
	local resolver = specID and FindSpecStyle or FindStyle
	local provider, id, expectedPath = resolver(GetConfiguredStyle(settings))
	if not provider then return end
	local ok, icon, path, size = pcall(provider.GetIdentityIcon, provider, classFile, nil, id, specID)
	-- Jiberish may return a different sheet if the selected asset is missing.
	if not ok or path ~= expectedPath or type(icon) ~= "table" or type(icon.texCoords) ~= "table" then return end
	local coords = icon.texCoords
	if #coords ~= 8 then return end
	for index = 1, 8 do
		local coord = coords[index]
		if type(coord) ~= "number" or coord ~= coord or coord < 0 or coord > 1 then return end
	end
	return path, coords, size
end

local function ApplyIcon(texture, classFile, settings, specID)
	local path, coords = GetIcon(classFile, settings, specID)
	if not path or texture:SetTexture(path) == false then return false end
	texture:SetTexCoord(unpack(coords, 1, 8))
	return true
end

function Packs:Apply(texture, classFile, settings)
	return ApplyIcon(texture, classFile, settings)
end

function Packs:ApplySpec(texture, classFile, specID)
	if BFL:IsSecret(specID) or type(specID) ~= "number" then return false end
	return ApplyIcon(texture, classFile, nil, specID)
end

function Packs:GetMarkup(classFile, iconSize)
	local path, uv, size = GetIcon(classFile)
	if not path or path:find("[:|]") or type(size) ~= "number" or not (size > 0 and size <= 16384 and size % 1 == 0) then return end
	-- Inline textures accept a rectangle in pixels, while Texture accepts all four corners.
	if uv[1] ~= uv[3] or uv[2] ~= uv[6] or uv[4] ~= uv[8] or uv[5] ~= uv[7] then return end
	return string.format("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t", path, iconSize, iconSize, size, size,
		math.floor(uv[1] * size + .5), math.floor(uv[5] * size + .5),
		math.floor(uv[2] * size + .5), math.floor(uv[4] * size + .5))
end
