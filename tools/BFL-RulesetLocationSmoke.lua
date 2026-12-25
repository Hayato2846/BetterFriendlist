-- Lua 5.4: lua tools/BFL-RulesetLocationSmoke.lua <repo> <Forever UI source>
-- Production compatibility helpers with native Camelot name formatting. The
-- sentinels cover our guards; they do not reproduce native secret execution.
local repo = assert(arg[1], "repository root is required")
local AddOns = dofile(repo .. "/tools/BFL-SmokeAddOns.lua")
local forever = assert(arg[2], "Forever UI source root is required")
local function read(root, path)
	local file = assert(io.open(root .. "/" .. path, "rb"))
	local source = file:read("*a"); file:close(); return source
end
local assertions = 0
local function equal(actual, expected, message)
	assertions = assertions + 1
	assert(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local restricted = setmetatable({}, {
	__index = function() error("Restricted table indexed") end,
	__pairs = function() error("Restricted table enumerated") end,
	__tostring = function() error("Restricted data formatted") end,
})
local secret = setmetatable({}, { __tostring = function() error("Secret formatted") end })
local BFL = { IsForever = false, L = {}, modules = {} }
function BFL:IsSecret(value) return rawequal(value, secret) end
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
function BFL:RegisterLocale() end
local regional, firstName, surname = true, "Ada", "Lovelace"
local calls, presetReads = {}, 0
local env = setmetatable({
	SlashCmdList = {},
	BNET_CLIENT_WOW = "WoW", FULL_PLAYER_NAME = "%s-%s",
	BFL_LOCALE_ENUS = BFL.L,
	LE_REALM_RELATION_SAME = 1,
	Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } },
	RegionalUniqueNamesEnabled = function() return regional end,
	issecrettable = function(value) return rawequal(value, restricted) end,
	GetNormalizedRealmName = function() return "Home" end,
	UnitExists = function(unit) return unit == "raid1" end,
	UnitNameUnmodified = function() return firstName, surname end,
	UnitName = function() return firstName, surname end,
	UnitFullName = function() return firstName, "Other Realm" end,
	UnitRealmRelationship = function() return 1 end,
	strmatch = string.match,
	C_GameRules = setmetatable({ GetForeverExperiencePreset = function() presetReads = presetReads + 1; return 1 end },
		{ __index = function() error("Player rules are not friend metadata") end }),
	C_PartyInfo = { PromoteToAssistant = function(name, exact) calls[#calls + 1] = { name, exact } end },
}, { __index = _G })
env._G = env
local function execute(source, label)
	return assert(load(source, "@" .. label, "t", env))("BetterFriendlist", BFL)
end
execute(read(repo, "Locales/enUS.lua"), "English locale")
execute(read(repo, "Utils/ClassicCompat.lua"), "ClassicCompat")
execute(read(AddOns(forever), "Blizzard_FrameXMLUtil/Camelot/NameUtil.lua"), "native Camelot NameUtil")
local function location(info, fallback, text, kind, message, withoutRealmEvidence)
	local actual, actualKind, evidence = BFL.GetWoWAccountLocation(info, fallback)
	equal(actual, text, message)
	equal(actualKind, kind, message .. " kind")
	if kind == "ruleset" and text ~= "" and not withoutRealmEvidence then
		equal(type(evidence), "string", message .. " has readable target realm evidence")
	else
		equal(evidence, nil, message .. " has no unverified realm evidence")
	end
end
local function game(project)
	return { clientProgram = "WoW", wowProjectID = project, realmName = "InternalRealm", realmDisplayName = "Display Realm" }
end

-- Retail may see a Forever friend without loading WOW_PROJECT_CAMELOT.
equal(env.WOW_PROJECT_CAMELOT, nil, "Retail does not need the Camelot global")
equal(env.GAMETYPE_NORMAL, nil, "Realm labels do not require Glue's Normal global")
equal(env.PVP_PARENTHESES, nil, "Realm labels do not require Glue's PvP global")
equal(env.RP_PARENTHESES, nil, "Realm labels do not require Glue's RP global")
location(game(18), "Fallback", "", "ruleset", "Forever friends never expose their realm from Retail")
do
	local account = game(18)
	account.ruleSetDisplayName = "  Seasonal Adventure  "
	account.richPresence = "Forever · PvP · Westfall"
	local label, kind, _, zone, key, token = BFL.GetWoWAccountLocation(account)
	equal(label, "Seasonal Adventure", "Blizzard's display label takes precedence over structured presence")
	equal(kind, "ruleset", "A native label is a ruleset, never a realm")
	equal(zone, "Westfall", "An unfamiliar native label keeps the presence zone separate")
	equal(key, "RULESET_TYPE_PVP", "An unfamiliar display label preserves the existing locale key")
	equal(token, "PVP", "An unfamiliar label never becomes a grouping token")
	equal(account.ruleSetDisplayName, "  Seasonal Adventure  ", "The native label is never modified")
	for _, invalid in ipairs({ "", "  ", 42, false, secret }) do
		account.ruleSetDisplayName = invalid
		location(account, "Fallback", "PvP", "ruleset", "Inaccessible or invalid labels retain the old presence", true)
	end
	account.ruleSetDisplayName, account.richPresence = "Roleplay PvP", nil
	location(account, nil, "Roleplay PvP", "ruleset", "A readable label recovers after a restricted one", true)
	equal(select(6, BFL.GetWoWAccountLocation(account)), "RPPVP", "Native aliases share the canonical filter token")
	account.ruleSetDisplayName, account.wowProjectID = "Seasonal Adventure", 0
	location(account, nil, "Seasonal Adventure", "ruleset", "An explicit native label works without a project", true)
	equal(select(6, BFL.GetWoWAccountLocation(account)), nil, "A new label does not create an unknown group")
	account.wowProjectID, account.richPresence = 1, "Forever · PvP · Westfall"
	account.realmName = "CAMWOW US1 Realm 2 pVp (PVP) New"
	local current, _, _, staleZone, _, staleToken = BFL.GetWoWAccountLocation(account)
	equal(current, "Seasonal Adventure", "A different WoW project can supply its own native ruleset")
	equal(staleZone, nil, "A new project never borrows the previous Forever zone")
	equal(staleToken, nil, "A new project never inherits the previous Forever filter or realm")
	account.realmName = "InternalRealm"
	account.clientProgram = "App"
	location(account, nil, "", "realm", "Other games never borrow a native WoW ruleset")
	account.clientProgram, account.wowProjectID, account.ruleSetDisplayName = "WoW", 1, secret
	location(account, nil, "Display Realm", "realm", "An unreadable label cannot hide a valid Retail realm")
end
for _, example in ipairs({
	{ "CAMWOW AU1 Realm 2 PVP (PVP) New", "PvP" },
	{ "CAMWOW US2 Realm 1 PVE (Normal) Full", "Normal" },
	{ "CAMWOW US1 Realm 9 RPPVP (RPPVP) New", "RP-PvP" },
	{ "CAMWOW AU1 Realm 3 RP (RP) New", "RP" },
	{ "camwow au1 realm 2 pvp (pvp) new", "PvP" },
	{ "CamWoW us1 realm 9 rpPvP (rpPvp) New", "RP-PvP" },
	-- Actual raw/normalized realms from all four live EU5 diagnostic characters.
	{ "CAMWOW EU5 Realm 5 PvE", "Normal" },
	{ "CAMWOWEU5Realm5PvE", "Normal" },
	{ "CAMWOW EU5 Realm 6 PvP", "PvP" },
	{ "CAMWOWEU5Realm6PvP", "PvP" },
	{ "CAMWOW EU5 Realm 10 RP", "RP" },
	{ "CAMWOWEU5Realm10RP", "RP" },
	{ "CAMWOW EU5 Realm 9 RP PvP", "RP-PvP" },
	{ "CAMWOWEU5Realm9RPPvP", "RP-PvP" },
	{ "camwoweu5realm9rppvp", "RP-PvP" },
	{ "CAMWOW EU5 Realm 9 rp\tPvP", "RP-PvP" },
	{ "CAMWOW EU5 Realm 9 RP PvP (RP PvP) New", "RP-PvP" },
	{ "CAMWOWAU1Realm2PVP", "PvP" },
	{ "CAMWOWUS2Realm1PVE", "Normal" },
	{ "CAMWOWUS1Realm9RPPVP", "RP-PvP" },
	{ "CAMWOWAU1Realm3RP", "RP" },
	{ "PVE", "Normal" }, { "Normal", "Normal" }, { "Realm RP-PVP", "RP-PvP" },
	{ "Roleplay PvP", "RP-PvP" }, { "CAMWOW EU5 Realm 9 RP-PvP", "RP-PvP" },
	{ "PVP_SUFFIX", "" }, { "PrefixPVP", "" }, { "PVP2", "" },
	{ "XRP", "" }, { "RPPVPX", "" }, { "PVE PVP", "" },
	{ "OtherRealm9RPPVP", "" }, { "PrefixCAMWOWEU5Realm9RPPVP", "" },
	{ "CAMWOWEU5Realm9RPPVPsuffix", "" }, { "CAMWOWEU5Realm9RPPVP2", "" },
	{ "CAMWOWEURealm9RPPVP", "" }, { "CAMWOWEU5RealmRPPVP", "" },
	{ "CAMWOWEU5Realm9PVP_SUFFIX", "" }, { "XRP PvPX", "" },
}) do
	local account = game(18)
	account.realmName, account.realmDisplayName = example[1], nil
	location(account, "Fallback", example[2], "ruleset", "Exact target realm tokens: " .. example[1])
end
local displayOnlyRuleset = game(18)
displayOnlyRuleset.realmName, displayOnlyRuleset.realmDisplayName = nil, "CAMWOW US1 Realm 9 RPPVP (RPPVP) New"
location(displayOnlyRuleset, "Fallback", "RP-PvP", "ruleset", "The target display realm is an explicit fallback")
displayOnlyRuleset.realmDisplayName = "CAMWOWEU5Realm9RPPvP"
location(displayOnlyRuleset, "Fallback", "RP-PvP", "ruleset", "The normalized target display realm also retains RP-PvP")
local _, _, displayEvidence = BFL.GetWoWAccountLocation(displayOnlyRuleset)
equal(displayEvidence, "CAMWOWEU5Realm9RPPvP", "Display realm evidence retains the exact readable source text")
displayOnlyRuleset.realmName, displayOnlyRuleset.realmDisplayName = secret, "Realm PVE"
location(displayOnlyRuleset, "Fallback", "Normal", "ruleset", "A readable target display realm survives hidden raw text")
BFL.L.RULESET_TYPE_NORMAL, BFL.L.RULESET_TYPE_RPPVP = "Normal localisé", "JdR-JcJ"
env.GAMETYPE_NORMAL, env.PVP_PARENTHESES, env.RP_PARENTHESES = "Wrong difficulty", "(Wrong PvP)", "(Wrong RP)"
displayOnlyRuleset.realmDisplayName = "Realm RPPVP"
location(displayOnlyRuleset, "Fallback", "JdR-JcJ", "ruleset", "Addon locale labels override unrelated Glue globals")
displayOnlyRuleset.realmDisplayName = "Realm PVE"
location(displayOnlyRuleset, "Fallback", "Normal localisé", "ruleset", "Normal comes from the locale catalog, not difficulty or Glue labels")
env.GAMETYPE_NORMAL, env.PVP_PARENTHESES, env.RP_PARENTHESES = nil, nil, nil
execute(read(repo, "Locales/enUS.lua"), "Restore English locale")
for _, example in ipairs({
	{ "Westfall - CAMWOW EU5 Realm 5 PvE", "Normal" },
	{ "Westfall - CAMWOW EU5 Realm 6 PvP", "PvP" },
	{ "Westfall - CAMWOW EU5 Realm 10 RP", "RP" },
	{ "Westfall - CAMWOW EU5 Realm 9 RP PvP", "RP-PvP" },
	{ "Westfall - camwoweu5realm9rppvp", "RP-PvP" },
	{ "Westfall - PvP", "" }, { "Battleground PvP", "" },
	{ "Westfall - OtherRealm9RPPVP", "" },
	{ "Westfall - CAMWOWEU5Realm9RPPVPSUFFIX", "" },
}) do
	local account = game(18)
	account.realmName, account.realmDisplayName, account.richPresence = nil, nil, example[1]
	location(account, "CAMWOW EU5 Realm 6 PvP", example[2], "ruleset", "Only the target's CAMWOW presence suffix can supply missing realm data")
end
local unknownTarget = game(18)
for _, separator in ipairs({ " - ", " · " }) do
	for _, variant in ipairs({ { "Normal", "Normal" }, { "PvE", "Normal" }, { "PvP", "PvP" },
		{ "RP", "RP" }, { "RP-PvP", "RP-PvP" }, { "RP PvP", "RP-PvP" },
		{ "Roleplay", "RP" }, { "Roleplaying", "RP" }, { "Roleplay PvP", "RP-PvP" },
		{ "Roleplay-PvP", "RP-PvP" }, { "Roleplay‑PvP", "RP-PvP" },
		{ "Rollenspiel", "RP" }, { "Rollenspiel-PvP", "RP-PvP" }, { "JcJ", "PvP" },
		{ "Jeu de rôle", "RP" }, { "Jeu de rôle JcJ", "RP-PvP" }, { "JdR-JcJ", "RP-PvP" },
		{ "Juego de rol con JcJ", "RP-PvP" }, { "Interpretação JxJ", "RP-PvP" },
		{ "Normale", "Normal" }, { "GdR-PvP", "RP-PvP" }, { "Обычный", "Normal" },
		{ "Ролевая игра, PvP", "RP-PvP" }, { "역할극-전쟁", "RP-PvP" },
		{ "Hardcore", "Hardcore" }, { "Extrême", "Hardcore" }, { "Extremo", "Hardcore" },
		{ "Героический", "Hardcore" }, { "하드코어", "Hardcore" },
		{ "专家模式", "Hardcore" }, { "專家模式", "Hardcore" },
		{ "普通", "Normal" }, { "角色扮演-PvP", "RP-PvP" } }) do
		local account = game(18)
		account.realmID, account.realmName, account.realmDisplayName = 0, "", ""
		account.richPresence = "Forever" .. separator .. variant[1] .. separator .. "Ashenvale"
		location(account, "CAMWOW EU5 Realm 6 PvP", variant[2], "ruleset", "Structured ruleset: " .. variant[1], true)
		equal(select(4, BFL.GetWoWAccountLocation(account)), "Ashenvale", "Presence area is separate from ruleset evidence")
		equal(account.realmName, "", "Presence parsing preserves the redacted realm name")
	end
end
for _, example in ipairs({
	{ "永恆 - PvP - 辛特蘭", "PvP", "辛特蘭" },
	{ "魔獸世界：永恆 · 普通 · 辛特蘭", "Normal", "辛特蘭" },
	{ "无限 - 普通 - 辛特兰", "Normal", "辛特兰" },
	{ "魔兽世界：无限 · PvP · 辛特兰", "PvP", "辛特兰" },
	{ "永恒 - 普通 - 辛特兰", "Normal", "辛特兰" },
	{ "魔兽世界:永恒 - PvP - 辛特兰", "PvP", "辛特兰" },
	{ "포에버 - 일반 - 잿빛 골짜기", "Normal", "잿빛 골짜기" },
	{ "월드 오브 워크래프트: 포에버 · 전쟁 · 잿빛 골짜기", "PvP", "잿빛 골짜기" },
	{ "World of Warcraft: Forever - PvP - Ashenvale", "PvP", "Ashenvale" },
}) do
	local account = { clientProgram = "WoW", wowProjectID = 0, richPresence = example[1] }
	location(account, nil, example[2], "ruleset", "Localized product works without the project ID", true)
	equal(select(4, BFL.GetWoWAccountLocation(account)), example[3], "Localized presence keeps the zone separate")
	account.wowProjectID = 1
	location(account, nil, "", "realm", "Localized presence cannot override an explicit Retail project")
end
for _, presence in ipairs({ "Forever · Unknown activity", "Forever · Unknown · ", "WoW · PvP · Ashenvale",
	"不是永恆 - PvP - 辛特蘭",
	"Forever - |cffff0000Unknown|r - Ashenvale", "Forever - CAMWOWEU5Realm12NewRule - Ashenvale",
	"Forever - Unknown - Ashenvale - Extra",
	"Battlefield PvP", "Ashenvale - PvP", "Forever · Normal · Ashenvale · Extra" }) do
	local account = game(18)
	account.realmName, account.realmDisplayName, account.richPresence = nil, nil, presence
	location(account, nil, "", "ruleset", "Unrecognized presence is not a realm ruleset")
end
local statusAccount = game(18)
statusAccount.realmName, statusAccount.realmDisplayName = nil, nil
statusAccount.richPresence = "Forever · Normal · PvP Arena"
location(statusAccount, nil, "Normal", "ruleset", "PvP in the zone cannot override the explicit Normal segment", true)
statusAccount.realmName = "CAMWOW EU5 Realm 6 PvP"
location(statusAccount, nil, "Normal", "ruleset", "The display prefers the explicit status over cached realm metadata", true)
statusAccount.realmName = ""
statusAccount.richPresence = "Forever - RP-PvP - Lune-d’Argent"
equal(select(4, BFL.GetWoWAccountLocation(statusAccount)), "Lune-d’Argent", "Zone hyphens and glyphs are preserved")
equal(select(5, BFL.GetWoWAccountLocation(statusAccount)), "RULESET_TYPE_RPPVP", "The stable ruleset locale key is available to stored snapshots")
equal(select(6, BFL.GetWoWAccountLocation(statusAccount)), "RPPVP", "The canonical ruleset token is available to search and filters")
statusAccount.richPresence = "WoW: Forever · Roleplay PvP · A - B"
location(statusAccount, nil, "RP-PvP", "ruleset", "A recognized product variant keeps the combined ruleset", true)
equal(select(4, BFL.GetWoWAccountLocation(statusAccount)), "A - B", "Zone text after the ruleset retains a spaced hyphen")
statusAccount.richPresence = "Forever - RP-PvP - Porte·Nuit"
location(statusAccount, nil, "RP-PvP", "ruleset", "A middle dot inside an area name is not a separator", true)
equal(select(4, BFL.GetWoWAccountLocation(statusAccount)), "Porte·Nuit", "The recovered area retains its original punctuation")
for _, presence in ipairs({ "Forever · RP-PvP", "Forever · RP-PvP · ", "Forever - Roleplay PvP" }) do
	statusAccount.richPresence = presence
	location(statusAccount, nil, "RP-PvP", "ruleset", "An identified ruleset can arrive without a zone", true)
	equal(select(4, BFL.GetWoWAccountLocation(statusAccount)), "", "A missing zone cannot inherit the product text")
end
statusAccount.richPresence = "Forever - Unfamiliar Ruleset - Ashenvale"
location(statusAccount, nil, "Unfamiliar Ruleset", "ruleset", "A structured unfamiliar ruleset keeps its original label", true)
equal(select(4, BFL.GetWoWAccountLocation(statusAccount)), "Ashenvale", "An unfamiliar ruleset does not replace a real zone")
equal(select(5, BFL.GetWoWAccountLocation(statusAccount)), nil, "A display-only label has no ruleset locale key")
equal(select(6, BFL.GetWoWAccountLocation(statusAccount)), nil, "A display-only label has no recognized ruleset token")
statusAccount.realmDisplayName = "Normal"
location(statusAccount, nil, "Normal", "ruleset", "An established label takes precedence over display-only text")
statusAccount.realmDisplayName, statusAccount.richPresence = "Normal", "Forever - Roleplay PvP - Ashenvale"
location(statusAccount, nil, "RP-PvP", "ruleset", "Explicit presence wins over a generic display label", true)
statusAccount.realmName = "CAMWOWEU5Realm10RP"
location(statusAccount, nil, "RP-PvP", "ruleset", "The current explicit ruleset wins over a cached roleplay shard", true)
statusAccount.realmName, statusAccount.realmDisplayName = nil, nil
for _, account in ipairs({
	{ clientProgram = "WoW", wowProjectID = 0, richPresence = "Forever · Roleplay PvP · Ashenvale" },
	{ clientProgram = "WoW", subIcon = "WoWF", realmDisplayName = "Roleplay PvP" },
	{ clientProgram = "WoW", realmName = "CAMWOWEU5Realm9RPPvP" },
}) do
	location(account, nil, "RP-PvP", "ruleset", "Reduced accounts with Forever evidence retain their ruleset", account.richPresence ~= nil)
end
location({ clientProgram = "WoW", wowProjectID = 0, realmName = "Moon Guard" },
	nil, "Moon Guard", "realm", "A zero project identifier alone is not Forever evidence")
location({ clientProgram = "WoW", wowProjectID = 1, subIcon = "WoWF", realmName = "Retail Realm",
	richPresence = "Forever - Roleplay PvP - Ashenvale" },
	nil, "Retail Realm", "realm", "An explicit non-Forever project wins over stale Forever indicators")
statusAccount.wowProjectID = 1
location(statusAccount, nil, "", "realm", "The presence format cannot classify a normal Retail account as Forever")
statusAccount.wowProjectID, statusAccount.richPresence = 18, secret
location(statusAccount, nil, "", "ruleset", "Restricted structured presence is rejected before parsing")
unknownTarget.realmName, unknownTarget.realmDisplayName, unknownTarget.richPresence = nil, nil, secret
location(unknownTarget, "CAMWOW EU5 Realm 6 PvP", "", "ruleset", "Secret presence cannot activate an unrelated caller fallback")
unknownTarget.richPresence = nil
location(unknownTarget, "CAMWOW EU5 Realm 6 PvP", "", "ruleset", "A caller's own realm never classifies an unknown friend")
unknownTarget.richPresence = "Westfall - camwow EU5 Realm 9 RP PvP"
local _, _, presenceEvidence = BFL.GetWoWAccountLocation(unknownTarget)
equal(presenceEvidence, "camwow EU5 Realm 9 RP PvP", "Presence evidence contains only the exact target realm suffix")
equal(unknownTarget.richPresence, "Westfall - camwow EU5 Realm 9 RP PvP", "Evidence extraction never edits native rich presence")
equal(unknownTarget.realmName, nil, "Evidence extraction never populates a native realm field")
unknownTarget.realmName = "CaMwOw EU5 Realm 6 pVp"
local _, _, rawEvidence = BFL.GetWoWAccountLocation(unknownTarget)
equal(rawEvidence, unknownTarget.realmName, "Raw realm evidence retains the original capitalization")
location(game(1), "Fallback", "Display Realm", "realm", "Retail friends keep their display realm")
location(game(2), "Fallback", "Display Realm", "realm", "Classic friends keep their display realm")
local regular = game(1)
regular.realmDisplayName = nil
location(regular, "Fallback", "InternalRealm", "realm", "Raw realm is a normal-client fallback")
regular.realmName = nil
location(regular, "Fallback", "Fallback", "realm", "Caller fallback remains display-only")
location(nil, "Fallback", "Fallback", "realm", "Traditional local friends can use a known realm")
location(game(nil), "Fallback", "Display Realm", "realm", "Unmarked data retains normal Retail behavior")
location({ clientProgram = "App", wowProjectID = 1 }, "Fallback", "", "realm", "Other games cannot borrow a WoW realm")
location(restricted, "Fallback", "", "realm", "Secret tables are rejected before indexing")
env.issecrettable = nil
env.canaccesstable = function(value) return not rawequal(value, restricted) end
location(restricted, "Fallback", "", "realm", "Inaccessible account tables are rejected before looking up native labels")
env.canaccesstable = nil
env.issecrettable = function(value) return rawequal(value, restricted) end
location(secret, "Fallback", "", "realm", "Secret values are rejected before use")
local hidden = game(secret)
location(hidden, "Fallback", "", "realm", "An unreadable project cannot select an unrelated realm")
regular.realmDisplayName, regular.realmName = secret, secret
location(regular, secret, "", "realm", "Secret strings are never formatted or returned")

-- Reuse one native record across client changes, including inconsistent
-- presence data until the next Battle.net update. Never mutate its contents.
local changingAccount = game(18)
for _, presence in ipairs({ "Forever · Normal · Ashenvale", "Forever - PvP - Elwynn", "Forever - Roleplay PvP - Elwynn",
	"Westfall - CAMWOW EU5 Realm 9 RP PvP" }) do
	changingAccount.richPresence, changingAccount.wowProjectID = presence, 18
	equal(BFL.GetGameAccountRichPresence(changingAccount), presence, "Forever keeps its own presence")
	for _, project in ipairs({ 1, 2 }) do
		changingAccount.wowProjectID = project
		equal(BFL.GetGameAccountRichPresence(changingAccount), nil, "Other WoW clients do not reuse Forever presence")
		equal(changingAccount.richPresence, presence, "Filtering never modifies the native snapshot")
	end
	changingAccount.wowProjectID = 18
	equal(BFL.GetGameAccountRichPresence(changingAccount), presence, "Returning to Forever recovers without a cached empty value")
end
changingAccount.wowProjectID, changingAccount.richPresence = 1, "Stormwind - Normal"
equal(BFL.GetGameAccountRichPresence(changingAccount), "Stormwind - Normal", "Current Retail presence remains intact")
changingAccount.richPresence = "PvP Arena"
equal(BFL.GetGameAccountRichPresence(changingAccount), "PvP Arena", "Generic PvP text is not classified as Forever")
changingAccount.richPresence = secret
equal(BFL.GetGameAccountRichPresence(changingAccount), nil, "Restricted presence is never parsed")
changingAccount.richPresence, changingAccount.wowProjectID = "Forever · PvP · Elwynn", secret
equal(BFL.GetGameAccountRichPresence(changingAccount), nil, "Restricted projects are not compared")
equal(BFL.GetGameAccountRichPresence(restricted), nil, "Restricted account tables are not indexed")
equal(BFL.GetGameAccountRichPresence(secret), nil, "Secret accounts are not inspected")
equal(BFL.GetGameAccountRichPresence({ clientProgram = "D3", wowProjectID = 1, richPresence = "Adventure Mode" }),
	"Adventure Mode", "Other games retain their normal status")

BFL.IsForever = true
env.GetRealmName = function() return "CAMWOW EU5 Realm 5 PvE" end
local inviteAccount = { clientProgram = "WoW", wowProjectID = 18, richPresence = "Forever - Roleplay PvP - Ashenvale" }
equal(select(2, BFL.GetForeverRulesetInviteRestriction(inviteAccount)), nil, "Display-only aliases do not change invite decisions")
inviteAccount.richPresence = "Forever - RP-PvP - Ashenvale"
equal(select(2, BFL.GetForeverRulesetInviteRestriction(inviteAccount)), "RPPVP", "Existing canonical invite evidence still works")
inviteAccount.richPresence = "Forever - Hardcore - Ashenvale"
equal(select(2, BFL.GetForeverRulesetInviteRestriction(inviteAccount)), nil, "Hardcore text alone cannot forbid an invitation")
equal(select(6, BFL.GetWoWAccountLocation(inviteAccount)), "HARDCORE", "Hardcore remains available to social filters")
equal(BFL.Compat.GetForeverRulesetSearchToken("Extrême"), "HARDCORE", "Search recognizes a different client's Hardcore label")
equal(BFL.Compat.GetForeverRulesetSearchToken("Hardcore Valley"), nil, "A zone containing Hardcore is not a ruleset")
inviteAccount.richPresence = "Forever - Unfamiliar Ruleset - Ashenvale"
equal(BFL.GetForeverRulesetInviteRestriction(inviteAccount), nil, "An unfamiliar display label never affects invitations")
location(game(18), "Fallback", "", "ruleset", "Forever friends have no invented ruleset")
location(game(nil), "Fallback", "", "ruleset", "Projectless data in Forever has no realm")
location(nil, "Fallback", "", "ruleset", "Local Forever friends have no guessed realm")
location(restricted, "Fallback", "", "ruleset", "Restricted Forever accounts remain empty")
location(hidden, "Fallback", "", "ruleset", "Hidden Forever projects remain empty")
location(game(1), "Fallback", "Display Realm", "realm", "Retail friends retain realms when viewed in Forever")
location(game(2), "Fallback", "Display Realm", "realm", "Classic friends retain realms when viewed in Forever")
local future = game(18)
future.ruleset, future.ruleSetID, future.timerunningSeasonID = "Not documented", 9, 7
location(future, "Fallback", "", "ruleset", "Unverified fields and timerunning IDs cannot become ruleset evidence")
equal(future.realmDisplayName, "Display Realm", "Display helpers never mutate Blizzard snapshots")
equal(presetReads, 0, "The shared preset value cannot classify any friend's ruleset")

-- Shared names use the runtime surname separator, independently of location.
equal(BFL.NormalizePlayerIdentityName("Ada-Lovelace"), "Ada Lovelace", "Manual hyphen alias uses native spelling")
equal(BFL.NormalizePlayerIdentityName("Ada Lovelace", "Wrong Realm"), "Ada Lovelace", "A full regional name never appends a realm")
equal(BFL.NormalizePlayerIdentityName("Ada", "Lovelace"), "Ada Lovelace", "Separate surname follows native NameUtil")
equal(BFL.GetUnitPopupCharacterName({ name = "Ada", surname = "Lovelace", server = "Home" }),
	"Ada Lovelace", "Forever menu surnames remain part of the name")
local fullName, realm = BFL.SplitPlayerName("Ada-Lovelace")
equal(fullName, "Ada Lovelace", "Regional split retains the full character identity")
equal(realm, nil, "Regional split does not invent a realm")
equal(BFL.GetUnmodifiedUnitFullName("raid1"), "Ada Lovelace", "Native Camelot formatter retains the surname")
equal(BFL.PromoteToAssistant("raid1"), true, "Regional unit promotion remains available")
equal(calls[#calls][1], "Ada Lovelace", "Same-realm relationship never discards a surname")
equal(calls[#calls][2], true, "Resolved unit uses an exact name")
equal(BFL.PromoteToAssistant("Ada-Lovelace", true), true, "Manual alias can be promoted")
equal(calls[#calls][1], "Ada Lovelace", "Manual promotion uses native surname spelling")
firstName = secret
equal(BFL.PromoteToAssistant("raid1"), false, "Restricted unit names cannot reach a party action")
firstName = "Ada"
env.Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR = "-"
equal(BFL.NormalizePlayerIdentityName("Ada Lovelace"), "Ada-Lovelace", "Clients defining a hyphen separator remain supported")

regional = false
equal(BFL.NormalizePlayerIdentityName("Ada", "Other Realm"), "Ada-OtherRealm", "Traditional realm normalization is unchanged")
local character, actualRealm = BFL.SplitPlayerName("Ada-OtherRealm")
equal(character, "Ada", "Traditional split keeps the character")
equal(actualRealm, "OtherRealm", "Traditional split keeps the actual realm")
equal(BFL.NormalizePlayerIdentityName(secret), nil, "Secret identity inputs are rejected")
equal(BFL.GetUnitPopupCharacterName({ name = "Ada", surname = "Other Realm" }),
	"Ada-OtherRealm", "12.1.7 menu names restore the realm")
equal(BFL.GetUnitPopupCharacterName({ name = "Ada", server = "Other Realm" }),
	"Ada-OtherRealm", "legacy menu names restore the realm")
equal(BFL.GetUnitPopupCharacterName({ name = "Ada", surname = secret }), nil, "secret realm never resolves to the local friend")
local sentContext
env.UnitPopup_OpenMenu = function(_, data) sentContext = data end
local legacyContext = { name = "Ada", server = "OtherRealm" }
BFL.Compat.OpenNativeUnitPopupMenu("FRIEND", legacyContext)
equal(sentContext.name, "Ada-OtherRealm", "native menu input retains the realm for the Blizzard parser")
equal(legacyContext.name, "Ada", "the native fallback keeps the caller's context")
env.UnitPopup_OpenMenu = nil

local talebound = { clientProgram = "WoW", wowProjectID = 1, classID = 15, isOnline = true }
equal(BFL.GetTaleboundActivity(talebound), "Talebound", "readable Retail mode presence shows Talebound")
talebound.wowProjectID = 18
equal(BFL.GetTaleboundActivity(talebound), nil, "the class ID is scoped to Retail accounts")
talebound.wowProjectID, talebound.classID = 1, secret
equal(BFL.GetTaleboundActivity(talebound), nil, "secret class information leaves activity unknown")
talebound.classID, talebound.isOnline = 15, false
equal(BFL.GetTaleboundActivity(talebound), nil, "offline accounts have no current mode")
equal(BFL.GetTaleboundActivity(restricted), nil, "restricted presence records are skipped")

local identity = execute(read(repo, "Modules/ContactIdentity.lua"), "ContactIdentity")
equal(identity:ResolveContactKeyFromFriend(restricted), nil, "Restricted friend containers are rejected before indexing")
equal(identity:ResolveContactKeyFromContext(restricted), nil, "Restricted context containers are rejected before indexing")
equal(identity:ResolveContactKeyFromFriend(secret), nil, "Secret friend containers remain unavailable")
equal(identity:ResolveContactKeyFromContext(secret), nil, "Secret context containers remain unavailable")
equal(identity:ResolveContactKeyFromFriend({ gameAccountInfo = restricted }), nil, "Restricted nested game accounts are never indexed")
equal(identity:ResolveContactKeyFromFriend({ name = "Ada-Home", gameAccountInfo = restricted }), "player:Ada-Home", "Readable friend identity survives unavailable optional game data")
equal(identity:ResolveContactKeyFromFriend({ type = "bnet", battleTag = "Ada#1234", gameAccountInfo = restricted }), "bnet:Ada#1234", "A readable BattleTag does not require nested game data")
equal(identity:ResolveContactKeyFromContext({ bnetIDAccount = 42 }), "bnet:42", "Readable context IDs retain their existing semantics")
equal(identity:ResolveContactKeyFromFriend("bnet_Ada#1234"), "bnet:Ada#1234", "String contact identities remain supported")
env.issecrettable = function() error("Unavailable table restriction state") end
equal(identity:ResolveContactKeyFromFriend({ name = "Ada-Home" }), nil, "Failed table checks cannot authorize indexing")
equal(identity:ResolveContactKeyFromContext({ name = "Ada-Home" }), nil, "Failed context checks are conservative")
env.issecrettable = nil
equal(identity:ResolveContactKeyFromFriend({ name = "Ada-Home" }), "player:Ada-Home", "Clients without secret tables retain their behavior")

-- Run every real locale loader, keeping Glue globals absent throughout.
env.BFL_LOCALE = BFL.L
function BFL:RegisterLocale(_, loader) loader() end
local localizedProducts = { zhCN = "无限", zhTW = "永恆", koKR = "포에버" }
for _, locale in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW" }) do
	execute(read(repo, "Locales/" .. locale .. ".lua"), locale .. " locale")
	for _, example in ipairs({
		{ "CAMWOWEU5Realm5PvE", "RULESET_TYPE_NORMAL" },
		{ "CAMWOWEU5Realm6PvP", "RULESET_TYPE_PVP" },
		{ "CAMWOWEU5Realm10RP", "RULESET_TYPE_RP" },
		{ "CAMWOW EU5 Realm 9 RP PvP", "RULESET_TYPE_RPPVP" },
		{ "CAMWOW EU5 Realm 17 Hardcore", "RULESET_TYPE_HARDCORE" },
	}) do
		local account = game(18)
		account.realmName, account.realmDisplayName = example[1], nil
		assert(type(BFL.L[example[2]]) == "string" and BFL.L[example[2]] ~= "", locale .. " ruleset label is missing")
		location(account, "Fallback", BFL.L[example[2]], "ruleset", locale .. " labels work without Glue globals")
		account.realmID, account.realmName, account.realmDisplayName = 0, "", ""
		account.richPresence = (localizedProducts[locale] or "Forever") .. " · " .. BFL.L[example[2]] .. " · Ashenvale"
		location(account, "Fallback", BFL.L[example[2]], "ruleset", locale .. " structured presence works with blank realm fields", true)
	end
end
io.write("Ruleset/location smoke: " .. assertions .. " assertions passed\n")
