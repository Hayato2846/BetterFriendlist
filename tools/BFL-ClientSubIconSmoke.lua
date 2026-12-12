-- Lua 5.4: lua tools/BFL-ClientSubIconSmoke.lua <repo> [FriendsList source override]
-- Runs production row selection, texture loading and account comparisons.
-- Native texture APIs are mocked; actual artwork needs an in-game check.
local repo = assert(arg[1], "repository root is required")
local function read(path)
	local file = assert(io.open(path, "rb"))
	local content = file:read("*a"); file:close(); return content
end
local source = read(arg[2] or (repo .. "/Modules/FriendsList.lua"))
local function between(text, first, last)
	local start = assert(text:find(first, 1, true), "missing anchor: " .. first)
	local finish = assert(text:find(last, start + #first, true), "missing anchor: " .. last)
	return text:sub(start, finish - 1)
end
local assertions = 0
local function equal(actual, expected, message)
	assertions = assertions + 1
	assert(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local secret = setmetatable({}, { __tostring = function() error("A secret sub-icon must not be stringified") end })
local BFL = { IsClassic = false }
function BFL:IsSecret(value) return value == secret end
local env = setmetatable({ BFL = BFL, FriendsList = {}, SlashCmdList = {}, StaticPopupDialogs = {}, Enum = { ["TitleIconVersion"] = { Small = 0, Medium = 1 } },
	BNet_GetClientTexture = function(client) return "legacy:" .. client end,
	BNet_GetClientEmbeddedTexture = function(texture, width) return texture .. "@" .. width end,
}, { __index = _G })
local function execute(text, name)
	return assert(load(text, "@" .. name, "t", env))("BetterFriendlist", BFL)
end
execute(read(repo .. "/Utils/ClassicCompat.lua"), "Utils/ClassicCompat.lua")
execute(read(repo .. "/Utils/ClassUtils.lua"), "Utils/ClassUtils.lua")
local iconHelpers = between(source, "local function ApplyLegacyClientIcon(", "function FriendsList:UpdateMultiAccountRow(")
local rendererSource = read(arg[3] or (repo .. "/BetterFriendlist_DeferredViews/FriendsListRenderer.lua"))
local rowSelection = between(rendererSource, "\t\t\tlocal clientProgram = friend.gameAccountInfo.clientProgram", "\t\t\t-- Fade icon")
local apply, updateRow = execute(iconHelpers .. "\nlocal function updateRow(friend, button, modern)\n"
	.. rowSelection .. "\nend\nreturn ApplyClientIcon, updateRow", "production icon selection")
local compare = execute(between(source, "function FriendsList:IsReadableInviteRecord(", "function FriendsList:GetGameAccountInviteRestriction(")
	.. between(source, "local function AreSafeValuesEqual(", "local function IsVisibleGameAccount(")
	.. "\nreturn AreGameAccountInfosEqual", "production account comparison")
local function newTexture()
	local texture = {}
	function texture:SetTexture(value) self.value = value end
	texture.SetAtlas = function(self, atlas, useAtlasSize)
		self.value, self.useAtlasSize = atlas, useAtlasSize
	end
	function texture:GetTexture() return self.value end
	function texture:SetTexCoord(...) self.coords = { ... } end
	function texture:SetSize(width) self.width = width end
	function texture:SetDesaturated(value) self.desaturated = value end
	function texture:SetVertexColor(r, g, b)
		self.vertex = { r, g, b }
		self.desaturatedWhenTinted = self.desaturated
	end
	return texture
end
local calls, readySubIcon, resolvedSubIcon = {}, nil, nil
local textureAPI = {
	SetTitleIconTexture = function(texture, client, version, subIcon)
		calls[#calls + 1] = { client = client, version = version, subIcon = subIcon }
		texture:SetTexture("icon:" .. (subIcon or "default"))
	end,
	IsTitleIconTextureReady = function(_, _, subIcon) readySubIcon = subIcon; return true end,
	GetTitleIconTexture = function(_, _, callback, subIcon)
		resolvedSubIcon = subIcon
		callback(true, "icon:" .. (subIcon or "default"))
	end,
}
env["C_" .. "Texture"] = textureAPI
local button = { gameIcon = newTexture() }
local friend = { gameAccountInfo = { clientProgram = "WoW", wowProjectID = 18, subIcon = "forever" } }
updateRow(friend, button, true)
equal(button.gameIcon.value, "icon:forever", "The modern row selects Blizzard's account-specific artwork")
equal(calls[#calls].subIcon, "forever", "The native setter receives the sub-icon")
local rulesetIcon = newTexture()
env.FriendsList:SetForeverGroupIcon(rulesetIcon, 14)
equal(rulesetIcon.value, "icon:WoWF", "Ruleset headers request the native WoW Forever sub-icon")
equal(rulesetIcon.width, 14, "The header has its own icon size")
local count = #calls
updateRow(friend, button, true)
equal(#calls, count, "An unchanged variant retains its resolved icon")
friend.gameAccountInfo.subIcon = "retail"
updateRow(friend, button, true)
equal(button.gameIcon.value, "icon:retail", "Recycling a WoW row invalidates both caches when only the variant changes")
friend.gameAccountInfo.subIcon = nil
updateRow(friend, button, true)
equal(button.gameIcon.value, "icon:default", "Removing the variant restores the standard icon")
friend.gameAccountInfo.subIcon = secret
updateRow(friend, button, true)
equal(button.gameIcon.value, "icon:default", "A restricted variant never enters a cache key or native call")
equal(BFL.Compat.GetClientSubIcon(42), nil, "Non-string variants use the standard icon")
equal(BFL.Compat.GetClientSubIcon(""), nil, "Empty variants use the standard icon")

local traveler = { r = 0.4, g = 0.7, b = 0.9 }
env.RAID_CLASS_COLORS = { TRAVELER = traveler }
local availableAtlas = "logo-wow-retail"
local logoSheet = {
	file = 7312138,
	leftTexCoord = 645 / 1024, rightTexCoord = 965 / 1024,
	topTexCoord = 1 / 1024, bottomTexCoord = 321 / 1024,
}
textureAPI.GetAtlasInfo = function(atlas) return atlas == availableAtlas and logoSheet or nil end
local account = friend.gameAccountInfo
account.wowProjectID, account.classID, account.isOnline, account.subIcon = 1, 15, true, "retail"
button.gameIcon:SetSize(20, 20)
updateRow(friend, button, true)
equal(button.gameIcon.value, logoSheet.file, "Talebound uses the requested Retail logo's atlas sheet")
equal(button.gameIcon.width, 20, "Talebound preserves the existing row icon size")
equal(button.gameIcon.coords[1], 729 / 1024, "The crop trims the transparent left margin")
equal(button.gameIcon.coords[2], 889 / 1024, "The crop trims the transparent right margin")
equal(button.gameIcon.coords[3], 85 / 1024, "The crop trims the transparent top margin")
equal(button.gameIcon.coords[4], 245 / 1024, "The crop trims the transparent bottom margin")
equal(button.gameIcon.desaturatedWhenTinted, true, "The logo is desaturated before applying the Traveler color")
equal(button.gameIcon.vertex[1], traveler.r, "The vertex red channel comes from Traveler")
equal(button.gameIcon.vertex[2], traveler.g, "The vertex green channel comes from Traveler")
equal(button.gameIcon.vertex[3], traveler.b, "The vertex blue channel comes from Traveler")
account.classID = 8
updateRow(friend, button, true)
equal(button.gameIcon.value, "icon:retail", "Returning to ordinary WoW restores the title icon on the same row")
equal(button.gameIcon.desaturated, false, "A recycled ordinary icon uses its full saturation")
equal(button.gameIcon.coords[1], 0, "A recycled ordinary icon resets the logo crop")
equal(button.gameIcon.coords[2], 1, "A recycled ordinary icon keeps the full texture width")
for _, channel in ipairs(button.gameIcon.vertex) do
	equal(channel, 1, "A recycled ordinary icon uses its original texture colors")
end
account.classID = 15
env.RAID_CLASS_COLORS = nil
local missingColor = { gameIcon = newTexture() }
updateRow(friend, missingColor, true)
equal(missingColor.gameIcon.value, "icon:retail", "A client without the Traveler color keeps the ordinary title icon")
env.RAID_CLASS_COLORS = { TRAVELER = traveler }
textureAPI.GetAtlasInfo = function() return nil end
execute(read(repo .. "/Utils/ClassicCompat.lua"), "Utils/ClassicCompat.lua (client without the Retail logo)")
local missingAtlas = { gameIcon = newTexture() }
updateRow(friend, missingAtlas, true)
equal(missingAtlas.gameIcon.value, "icon:retail", "A client without the Retail logo keeps the ordinary title icon")

apply(button.gameIcon, "WoW", 16, 0, false, nil, "forever")
equal(readySubIcon, "forever", "The legacy layout checks readiness for the correct variant")
equal(button.gameIcon.value, "icon:forever", "The legacy layout also selects the account-specific icon")
apply(button.gameIcon, "WoW", 16, 0, true, "preview-art", "forever")
equal(button.gameIcon.value, "preview-art", "Explicit Preview artwork remains independent of title variants")
equal(BFL:GetClientEmbeddedIcon("WoW", 16, "forever"), "icon:forever@16 ", "Menu and Broker markup resolves the variant")
equal(resolvedSubIcon, "forever", "The resolver receives the variant after its callback argument")
equal(BFL.GetClientProgramIconPrefix("WoW", 32, "forever"), "icon:forever@32 ", "Tooltip markup resolves the same variant")
equal(BFL.GetClientProgramIconPrefix("WoW", 32, secret), "icon:default@32 ", "Tooltip markup ignores restricted variants")
equal(compare({ clientProgram = "WoW", subIcon = "forever" }, { clientProgram = "WoW", subIcon = "retail" }), false,
	"A variant-only account update triggers a friend refresh")
equal(compare({ clientProgram = "WoW", subIcon = "forever" }, { clientProgram = "WoW", subIcon = "forever" }), true,
	"Identical account variants avoid unnecessary refreshes")

local callbacks = {}
textureAPI.SetTitleIconTexture = nil
textureAPI.IsTitleIconTextureReady = function(_, _, subIcon) readySubIcon = subIcon; return false end
textureAPI.GetTitleIconTexture = function(_, _, callback, subIcon) callbacks[subIcon] = callback end
local recycled = newTexture()
apply(recycled, "WoW", 16, 0, false, nil, "forever")
apply(recycled, "WoW", 16, 0, false, nil, "retail")
callbacks.forever(true, "stale-forever")
equal(recycled.value, nil, "A delayed response for a previous variant cannot paint a recycled row")
callbacks.retail(true, "current-retail")
equal(recycled.value, "current-retail", "The current variant's delayed response paints its row")

textureAPI.SetTitleIconTexture = function() end
textureAPI.IsTitleIconTextureReady = function() return true end
local pendingRuleset = newTexture()
env.FriendsList:SetForeverGroupIcon(pendingRuleset, 14)
equal(pendingRuleset.value:match("title%-icon%-wow$"), "title-icon-wow",
	"An accepted native call with no assigned art leaves the ruleset fallback visible")
callbacks.WoWF(true, "late-forever")
equal(pendingRuleset.value, "late-forever", "The native Forever sub-icon replaces its fallback after resolving")

env["C_" .. "Texture"] = nil
local fallback = newTexture()
env.FriendsList:SetForeverGroupIcon(fallback, 14)
equal(fallback.value:match("title%-icon%-wow$"), "title-icon-wow", "Ruleset headers use the bundled WoW icon when the native texture is unavailable")
local classic = newTexture()
apply(classic, "WoW", 16, nil, false)
equal(classic.value, "legacy:WoW", "Clients without the title API retain their legacy fallback")
equal(BFL:GetClientEmbeddedIcon("WoW", 16), "legacy:WoW@16 ", "Classic embedded icons still use the legacy fallback")
io.write("[OK] Client sub-icon smoke: " .. assertions .. " assertions passed\n")
