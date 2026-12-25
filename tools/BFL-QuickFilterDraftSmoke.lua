-- Run with Lua 5.4: lua tools/BFL-QuickFilterDraftSmoke.lua <repo>
local root = assert(arg[1], "repository root required")
local secret = {}
local restricted = setmetatable({}, {
	__index = function() error("read from a restricted table") end,
	__len = function() error("counted a restricted table") end,
})
local db = { enableBetaFeatures = true, quickFilter = "online" }
local BFL = { L = {}, modules = {}, IsMainline = true, HasSecretValues = true }
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
function BFL:GetModule(name) return self.modules[name] end
function BFL:IsSecret(value) return rawequal(value, secret) end

local env = setmetatable({
	BetterFriendlistDB = db, WOW_PROJECT_MAINLINE = 1, WOW_PROJECT_CAMELOT = 18, WOW_PROJECT_ID = 1, SlashCmdList = {},
	issecrettable = function(t) return rawequal(t, restricted) end,
	GetServerTime = function() return 100 * 86400 end, unpack = table.unpack,
}, { __index = _G })
local function run(path)
	assert(loadfile(root .. "/" .. path, "t", env))("BetterFriendlist", BFL)
end
run("Utils/ClassicCompat.lua")
run("Modules/FilterSortRegistry.lua")
run("BetterFriendlist_Settings/Modules/FilterSortEditor.lua")
local registry = BFL:GetModule("FilterSortRegistry")
local assertions = 0
local function check(ok, label)
	assert(ok, label)
	assertions = assertions + 1
end
local function condition(field, value, op)
	return { type = "condition", field = field, op = op or "is", value = value }
end
local function group(...)
	return { type = "group", op = "AND", children = { ... } }
end
local main = { type = "bnet", uid = "a", connected = true, ids = { "tag_tank", "tag_heal" }, tagText = "Tank Healer" }
local other = { type = "wow", uid = "b", connected = true, ids = { "tag_healer" }, tagText = "Healer" }
local offline = { type = "wow", uid = "c", connected = false, ids = {}, lastOnlineTime = 8 * 86400 }
local roster, restrictedMode, canInvite = { main, other, offline }, false, true
local tagsVisible, tagReads = true, 0
BFL.IsSocialActionRestricted = function() return restrictedMode end
BFL.StreamerMode = { IsActive = function() return db.streamerModeActive end }
BFL.modules.FriendsList = {
	GetFriendsForBackground = function() return roster end,
	IsReadableInviteRecord = function(_, row) return BFL.IsReadableGameAccountInfo(row) end,
	GetInvitableFilterTarget = function(_, row) return canInvite and row == main end,
}
BFL.modules.FriendTags = {
	CanDisplayTags = function(_, surface) return tagsVisible and surface == "search" end,
	GetTagIdsForFriend = function(_, friend, surface)
		assert(surface == "search" and not friend.settingsSample)
		tagReads = tagReads + 1
		return friend.ids
	end,
	GetSearchText = function(_, friend) return friend.tagText or "" end,
}
BFL.modules.DB = { GetFriendGroups = function(_, uid) return uid == "b" and { "custom_raid" } or {} end }
local refreshes, textUpdates, tooltipUpdates = 0, 0, 0
function BFL:ForceRefreshFriendsList()
	refreshes = refreshes + 1
end
BFL.modules.Broker = {
	ScheduleBrokerTextUpdate = function() textUpdates = textUpdates + 1 end,
	ScheduleObservedTooltipRefresh = function() tooltipUpdates = tooltipUpdates + 1 end,
}
local function count(ast, expected, size)
	local hits, total = registry:CountQuickFilterDraft(ast)
	check(hits == expected and total == size, ("draft count %s/%s, expected %s/%s"):format(
		tostring(hits), tostring(total), tostring(expected), tostring(size)))
end

local exact = group(condition("tagId", "tag_heal"))
local legacy = group(condition("tag", "Heal", "contains"))
local online = group(condition("online", true))
count(exact, 1, 3)
count(legacy, 2, 3)
count(group(condition("group", "custom_raid")), 1, 3)
count(group(condition("lastOnline", 90, "gte"), condition("online", false)), 1, 3)
count(group(condition("tagId", { "tag_healer", "tag_heal" }, "in")), 2, 3)
check(not db.customQuickFilters and not db.quickFilterOrder and not db.nextCustomQuickFilterId
	and db.quickFilter == "online" and not main._bflQuickFilterResults and refreshes == 0,
	"draft counting must not initialize saved data, change selection, cache hits or refresh")
local sampleReads = tagReads
check(registry:EvaluateSettingsFilterAST(exact, { settingsSample = true, sampleTagIDs = { "tag_heal" } })
	and tagReads == sampleReads, "preview uses only sample IDs")
local negated = group(condition("tagId", "tag_tank", "isnot"))
negated.negate = true
tagsVisible = false
count(exact, nil, nil)
check(not registry:EvaluateSettingsFilterAST(negated, main) and tagReads == sampleReads, "hidden tags stay private under NOT")
tagsVisible = true
for _, badIDs in ipairs({ secret, restricted, { secret } }) do
	local before = main.ids
	main.ids = badIDs
	count(exact, nil, nil)
	main.ids = before
end
local invite = group(condition("invitable", true), condition("tagId", "tag_heal"))
count(invite, 1, 3)
canInvite = false
count(invite, 0, 3)
BFL.IsMainline = false
count(invite, nil, nil)
BFL.IsMainline, canInvite = true, true

local previous = roster
for _, unavailable in ipairs({ {}, secret, restricted, { main, restricted }, { { connected = secret } },
	{ { settingsSample = true } }, { { bflSelf = true } } }) do
	roster = unavailable
	count(online, nil, nil)
end
roster = nil
count(online, nil, nil)
roster = previous
restrictedMode = true
count(online, nil, nil)
restrictedMode, db.streamerModeActive = false, true
count(online, nil, nil)
db.streamerModeActive, BFL.StreamerMode.maskBattleTag = false, true
count(online, nil, nil)
BFL.StreamerMode.maskBattleTag = false
count(online, 2, 3)

registry:NormalizeDB()
local draft = { name = "  Support  ", icon = "Interface/Icons/Spell_Holy_Heal", ast = exact, visible = true }
local version, order = registry.cacheVersion, #db.quickFilterOrder
check(not registry:SaveQuickFilterDraft("online", draft) and not registry:SaveQuickFilterDraft("missing", draft),
	"cannot overwrite a built-in or resurrect a deleted filter")
check(not registry:SaveQuickFilterDraft(nil, { name = "Broken", ast = group(condition("future", true)), visible = true }),
	"unknown conditions do not disappear into an empty rule")
check(version == registry.cacheVersion and db.nextCustomQuickFilterId == 1 and refreshes == 0, "rejected apply is inert")
local id = registry:SaveQuickFilterDraft(nil, draft)
check(id == "custom_filter_1" and db.quickFilter == "online" and #db.quickFilterOrder == order + 1
	and db.customQuickFilters[id].name == "Support" and db.quickFilterVisibility[id] and refreshes == 1,
	"apply creates one complete definition, keeps the active filter, and refreshes once")
draft.ast.children[1].value = "tag_healer"
check(registry:EvaluateQuickFilter(id, main) and not registry:EvaluateQuickFilter(id, other),
	"draft and stored AST do not alias")
db.quickFilter = id
check(registry:SaveQuickFilterDraft(id, draft) == id and not registry:EvaluateQuickFilter(id, main)
	and registry:EvaluateQuickFilter(id, other) and #db.quickFilterOrder == order + 1
	and db.nextCustomQuickFilterId == 2 and textUpdates == 1 and tooltipUpdates == 1 and refreshes == 2,
	"editing keeps ID/order and refreshes cached matches and active broker exactly once")
draft.visible = false
check(registry:SaveQuickFilterDraft(id, draft) == id and db.quickFilter == "all"
	and not db.quickFilterVisibility[id] and textUpdates == 2 and tooltipUpdates == 2,
	"hiding the active filter restores a visible selection")
db.enableBetaFeatures = false
count(online, nil, nil)
check(not registry:SaveQuickFilterDraft(id, draft) and refreshes == 3, "disabled beta cannot apply")
db.enableBetaFeatures = true

-- A copied built-in must inspect one eligible login, even with multiple clients.
local app = { clientProgram = "App", isOnline = true }
local sleeping = { clientProgram = "WoW", wowProjectID = 18, isOnline = false }
local retail = { clientProgram = "WoW", wowProjectID = 1, isOnline = true }
local forever = { clientProgram = "WoW", wowProjectID = 18, isOnline = true }
local mixed = { type = "bnet", connected = true, gameAccountInfo = app, gameAccounts = { app, sleeping, retail } }
local playing = { type = "bnet", connected = true, gameAccountInfo = forever, gameAccounts = { forever } }
BFL.IsForever = true
BFL.Compat.GetPlayerForeverSocialRuleset = function() return "PVE" end
BFL.GetWoWAccountLocation = function(account) return nil, nil, nil, nil, nil, account == forever and "PVE" or nil end
for _, name in ipairs({ "wow", "wowonline", "retail", "forever", "foreverruleset", "ingame" }) do
	local ast = registry:GetSettingsTemplateRules("filter", name)
	check(ast.children[1].field == "preset" and ast.children[1].value == name, "exact built-in copy: " .. name)
	for _, row in ipairs({ other, offline, mixed, playing }) do
		check(registry:EvaluateSettingsFilterAST(ast, row) == registry:EvaluateQuickFilter(name, row),
			"preset must match built-in " .. name)
	end
end
BFL.IsForever = false
for _, invalid in ipairs({ "foreverruleset", "invitable", id, "unknown" }) do
	count(group(condition("preset", invalid)), nil, nil)
end
-- Existing complex rules keep their original operators and negation.
local old = group(condition("client", { "App", "BSAp" }, "notin"), legacy)
old.op, old.negate = "OR", true
check(registry:SaveQuickFilterDraft(id, { ast = old, name = "Legacy", visible = true }) == id,
	"legacy selections remain editable even after the operator menu has changed")
registry:NormalizeDB()
local saved = db.customQuickFilters[id].ast
check(saved.negate and saved.op == "OR" and saved.children[1].op == "notin" and saved.children[1].value[2] == "BSAp"
	and saved.children[2].children[1].field == "tag", "legacy definitions retain group structure and tag text semantics")

-- Exercise the Settings model directly. No frame mocks or simulated clicks.
local L = BFL.L
env.BFL_LOCALE_ENUS = L
function BFL:RegisterLocale() end
run("Locales/enUS.lua")
local tab = { bflBuilderKind = "filter" }
local settings = BFL:RegisterModule("Settings", { GetFilterSortTabHost = function() return tab end })
BFL.modules.Groups = {
	GetAll = function() return { { id = "custom_raid", name = "Raid Team" }, { id = "nogroup", name = "Ungrouped", builtin = true } } end,
	GetDisplayOrder = function(_, entries) return entries end,
}
function BFL.modules.FriendTags:GetAllTagDefinitions()
	return { { id = "blizzard:healer", name = "Healer" }, { id = "tag_private", name = "Private" } }
end
function BFL.modules.FriendTags:ShouldIncludeTagOnSurface(tag, surface)
	return surface == "search" and tag.id ~= "tag_private"
end
run("BetterFriendlist_Settings/Modules/QuickFilterDrafts.lua")
local drafts = settings.QuickFilterDrafts
local function build()
	return drafts:Build(tab, registry:GetFilterFieldCatalog(), registry:GetQuickFilters(true))
end
local before = refreshes
drafts:Start(tab, "qf:blank", false)
local working, ctx = build()
local function validate(ast)
	working.ast = ast
	return drafts:Validate(working, ctx)
end
local empty = validate(working.ast)
check(empty.error == L.QF_EMPTY and empty.nameError == L.QF_NAME and #working.ast.children == 0,
	"blank template starts empty and cannot be applied")
local matchAll = drafts:Template(ctx, "all", false)
check(matchAll.matchAll and not drafts:Validate(matchAll, ctx).error, "a copy of All Friends is a valid match-all draft")
working.name = "  lEgAcY  "
check(validate(online).nameError == L.QF_DUPLICATE, "trimmed, case-insensitive duplicate name")
working.name = ctx.templates.lookup.online
check(validate(online).nameError == L.QF_DUPLICATE, "built-in name collision")
working.name = "My test filter"
check(validate(group(group())).error == L.QF_EMPTY, "nested empty group is invalid")
local range = condition("lastOnline", 30, "gte")
drafts:SetOperator(ctx, range, "between")
local bounds = group(range)
check(range.value[1] == 30 and validate(bounds).issues[range] == L.QF_RANGE, "missing upper bound stays missing")
for _, bad in ipairs({ { -1, 90 }, { 90, 30 }, { 0, math.huge }, { 0, "90" } }) do
	range.value = bad
	check(validate(bounds).error == L.QF_RANGE, "invalid range cannot apply")
end
range.value = { 30, 90 }
check(not validate(bounds).error and not working.invalid, "valid range clears earlier error")
check(settings:GetQuickFilterRuleLabel(range):find(L.SETTINGS_DURATION_DAYS, 1, true), "range label includes days")
range.value = { 0, 0 }
check(not validate(bounds).error, "zero is a valid explicit value")
drafts:SetOperator(ctx, range, "gte")
check(range.value == 0 and not validate(bounds).error, "changing operators preserves zero")
range.value = -1
check(validate(bounds).issues[range] == L.QF_NUMBER, "invalid number is associated with its row")
local clash = group(condition("online", false), condition("online", true))
local warning = validate(clash)
check(warning.warning == L.QF_CONFLICT and not warning.error, "AND conflict warns but does not block saving")
clash.op = "OR"
check(not validate(clash).warning, "alternatives are not a conflict")
check(ctx.options.group.lookup.custom_raid == "Raid Team" and not ctx.options.group.lookup.nogroup
	and not validate(group(condition("group", "custom_raid"))).error, "group choices keep stable IDs and display names")
check(validate(group(condition("group", "removed"))).error == L.QF_MISSING, "deleted group remains unresolved")
check(ctx.options.tagId.lookup["blizzard:healer"] and not ctx.options.tagId.lookup.tag_private
	and validate(group(condition("tagId", "tag_private"))).error == L.QF_MISSING, "hidden tags are not selectable")
local away = drafts:Template(ctx, "qf:away", false)
check(not drafts:Validate(away, ctx).error and away.ast.children[2].value[2] == 90, "offline template has bounded numeric input")
local team = drafts:Template(ctx, "qf:team", false)
check(drafts:Validate(team, ctx).error == L.QF_REQUIRED, "the group template waits for an explicit group choice")
team.ast.children[2].value = "custom_raid"
check(not drafts:Validate(team, ctx).error, "a group ID completes the template")
check(not ctx.recipes["qf:mythic"], "no Mythic+ preset without a searchable M+ tag")
local oldTags = BFL.modules.FriendTags.GetAllTagDefinitions
function BFL.modules.FriendTags:GetAllTagDefinitions()
	return { { id = "tag_keys", name = "M+" } }
end
local _, mythicCtx = build()
local myth = drafts:Template(mythicCtx, "qf:mythic", false)
check(not drafts:Validate(myth, mythicCtx).error and myth.ast.children[2].value == "tag_keys", "M+ template stores exact tag ID")
BFL.modules.FriendTags.GetAllTagDefinitions = oldTags
db.customQuickFilters[id].ast = condition("lastOnline", { min = 30, max = 90 }, "between")
local imported = drafts:Template(ctx, id, true)
check(not drafts:Validate(imported, ctx).error and imported.ast.children[1].value[1] == 30
	and db.customQuickFilters[id].ast.value.min == 30, "standalone imported rules with named bounds are editable without altering storage")
db.customQuickFilters[id].ast = saved
local healer = drafts:Template(ctx, "qf:healer", false)
check(healer and not drafts:Validate(healer, ctx).error, "available healer template is valid")
healer.ast.children[1].value = false
check(ctx.recipes["qf:healer"].children[1].value == true, "editing a template cannot change the recipe")
local nested = condition("online", true)
for _ = 1, registry.MAX_FILTER_DEPTH - 1 do nested = group(nested) end
check(not validate(nested).error, "maximum supported rule depth")
check(validate(group(nested)).error == L.QF_LIMIT, "condition beyond maximum depth is rejected")
local wide = group()
for _ = 1, registry.MAX_FILTER_NODES - 1 do table.insert(wide.children, condition("online", true)) end
check(not validate(wide).error, "maximum supported rule count")
table.insert(wide.children, condition("online", true))
check(validate(wide).error == L.QF_LIMIT, "excess nodes cannot be silently truncated")
check(validate(group(condition("client", ""))).error == L.QF_REQUIRED, "empty ordinary text still requires input")
local oldInGame = group(condition("online", true), condition("client", { "", "App", "BSAp" }, "notin"))
check(not validate(oldInGame).error, "legacy In Game copy accepts the intentional empty client exclusion")

drafts:Start(tab, id, true)
local existing, editCtx = build()
local editState = drafts:Validate(existing, editCtx)
check(not editState.error and not editState.nameError and existing.ast.negate and existing.ast.op == "OR",
	"opening an existing filter retains nested rules and its own name")
existing.ast.children[2].children[1].value = "Draft text"
check(saved.children[2].children[1].value == "Heal", "nested edit cannot change saved filter")
drafts:Close(tab)
check(not settings:GetQuickFilterDraft(), "closing hides pending preview")
drafts:Start(tab, id, true)
check(build() == existing and settings:GetQuickFilterDraft() == existing, "returning preserves the draft")
BFL.IsMainline = false
local _, classicCtx = build()
check(not classicCtx.byID.invitable and not classicCtx.recipes["qf:healer"], "unsupported client omits the invitation recipe")
BFL.IsMainline = true
local previousSession = drafts:Session(tab)
db.customQuickFilters = {}
local replacement = drafts:Session(tab)
check(replacement ~= previousSession and not replacement.active and not next(replacement.drafts)
	and not settings:GetQuickFilterDraft(), "profile replacement invalidates pending edits")
check(refreshes == before, "model changes never refresh the live list")

-- Smart Groups use the saved rules without depending on the active selection
-- or the filter menu. Their results never follow a recycled contact record.
local function smartDraft(ast)
	return { name = "My smart group", visible = false, smartGroup = true, ast = ast }
end
local function planFor(filterID)
	for _, plan in ipairs(registry:GetSmartGroupPlans() or {}) do
		if plan.id == filterID then return plan end
	end
end
registry:InvalidateCaches()
check(registry:GetSmartGroupPlans() == nil, "no active Smart Groups by default")
check(not registry:SaveQuickFilterDraft(nil, smartDraft(group())), "empty Smart Group cannot become All")
local smart = smartDraft(online)
local beforeText, beforeTooltip = textUpdates, tooltipUpdates
local smartID = assert(registry:SaveQuickFilterDraft(nil, smart))
local plans, plan = registry:GetSmartGroupPlans(), planFor(smartID)
check(plans and #plans == 1 and plans == registry:GetSmartGroupPlans() and plan.name == smart.name and plan.icon
	and plan.ast == db.customQuickFilters[smartID].ast and not registry:IsQuickFilterVisible(smartID)
	and db.quickFilter == "all", "hidden definition yields a reusable plan independent of the menu")
check(textUpdates == beforeText + 1 and tooltipUpdates == beforeTooltip + 1,
	"broker sees a new group while another filter is selected")
local row = { type = "wow", connected = true }
check(registry:EvaluateSmartGroup(plan, row), "online contact matches")
row.connected = false
check(not registry:EvaluateSmartGroup(plan, row) and not row._bflQuickFilterResults, "membership reacts without a record cache")
for _, invalid in ipairs({ secret, restricted, { connected = secret }, { connected = true, bflSelf = true } }) do
	check(not registry:EvaluateSmartGroup(plan, invalid), "restricted or self record excluded")
end
db.streamerModeActive = true
check(registry:EvaluateSmartGroup(plan, main), "neutral predicate still works in Streamer Mode")
db.streamerModeActive = false
db.enableBetaFeatures = false
check(not registry:GetSmartGroupPlans() and not registry:EvaluateSmartGroup(plan, main), "beta off suppresses plans and stale handles")
db.enableBetaFeatures = true
registry:NormalizeDB()
plan = planFor(smartID)
check(plan and db.customQuickFilters[smartID].smartGroup, "normalization retains Smart Group preference")
local copyID = registry:CreateCustomQuickFilter(smartID)
check(not db.customQuickFilters[copyID].smartGroup and not planFor(copyID), "duplicate starts without a group")
drafts:Start(tab, smartID, true)
local reopened, catalog = build()
local copy = drafts:Template(catalog, smartID, false)
check(reopened.smartGroup and not copy.smartGroup, "editor preserves owner setting but clears it on a copy")
local changed = smartDraft(invite)
changed.name = "Invite team"
beforeText, beforeTooltip = textUpdates, tooltipUpdates
check(registry:SaveQuickFilterDraft(smartID, changed) == smartID and not registry:EvaluateSmartGroup(plan, main)
	and textUpdates == beforeText + 1 and tooltipUpdates == beforeTooltip + 1, "editing hidden group invalidates consumers")
plan = planFor(smartID)
check(plan.name == changed.name and plan.usesTags and plan.usesInviteState and registry:EvaluateSmartGroup(plan, main),
	"rule and name updated together")
canInvite = false
check(not registry:EvaluateSmartGroup(plan, main), "invite eligibility is live")
canInvite = true
BFL.IsMainline = false
registry:InvalidateCaches()
check(not registry:GetSmartGroupPlans() and db.customQuickFilters[smartID].smartGroup, "unsupported group stays dormant")
BFL.IsMainline = true
registry:InvalidateCaches()
check(planFor(smartID), "available client restores dormant definition")

local function applyRule(ast)
	local applied = registry:SaveQuickFilterDraft(smartID, smartDraft(ast))
	return applied and planFor(applied)
end
do
	local friend = { type = "bnet", note = "Private", battleTag = "Test#1234", connected = true }
	for _, field in ipairs({ "note", "battleTag" }) do
		local ast = group(group(condition(field, "absent", "contains")))
		ast.children[1].negate = true
		local id = assert(registry:SaveQuickFilterDraft(nil, { name = "Privacy", ast = ast, visible = true }))
		check(registry:EvaluateQuickFilter(id, friend), "prime cached negative rule before masking")
		db.streamerModeActive = true
		check(not registry:EvaluateQuickFilter(id, friend), "privacy suppresses cached " .. field .. " filters")
		check(not registry:EvaluateSettingsFilterAST(ast, friend), "negation cannot reveal private preview fields")
		check(registry:EvaluateQuickFilter("online", friend), "neutral filters remain available")
		db.streamerModeActive = false
		BFL.StreamerMode.maskBattleTag = true
		check(not registry:EvaluateQuickFilter(id, friend), "native masking suppresses cached " .. field .. " filters")
		BFL.StreamerMode.maskBattleTag = false
		check(registry:EvaluateQuickFilter(id, friend), "unmasking restores the original result")
		registry:DeleteCustomQuickFilter(id)
	end
end
-- The preview's Illidan and Tyrande carry their flags only on the focused
-- Battle.net game account. A second login must not affect the displayed one.
do
	local available = group(condition("online", true), condition("afk", false), condition("dnd", false))
	local filter = smartDraft(available)
	filter.visible = true
	local filterID = assert(registry:SaveQuickFilterDraft(nil, filter))
	local availablePlan = planFor(filterID)
	local function matches(friend, expected, what)
		check(registry:EvaluateQuickFilter(filterID, friend) == expected
			and registry:EvaluateSmartGroup(availablePlan, friend) == expected
			and registry:EvaluateQuickFilter("hideafk", friend) == expected, what)
	end
	for key, field in pairs({ isGameBusy = "dnd", isDND = "dnd", isGameAFK = "afk", isAFK = "afk" }) do
		local presence = { type = "bnet", connected = true, isAFK = false, isDND = false, gameAccountInfo = { [key] = true } }
		matches(presence, false, "focused " .. key .. " excludes the contact from available")
		check(registry:EvaluateSettingsFilterAST(condition("status", field), presence)
			and registry:EvaluateSmartGroup(applyRule(group(condition(field, true))), presence), "focused " .. key .. " is searchable")
		local unknown = { type = "bnet", connected = true, gameAccountInfo = { [key] = secret } }
		matches(unknown, false, "unreadable " .. key .. " cannot prove availability")
		local afk, dnd = registry:GetFriendStatusFlags(unknown)
		check((field == "afk" and afk == nil and dnd == false) or (field == "dnd" and dnd == nil and afk == false),
			"public status helper preserves unknown " .. key)
		local negative = group(condition(field, true))
		negative.negate = true
		check(not registry:EvaluateSmartGroup(applyRule(negative), unknown), "NOT cannot invert a restricted flag")
		unknown.gameAccountInfo[key] = false
		matches(unknown, true, "temporary restriction was not cached")
	end
	matches({ type = "bnet", connected = true, gameAccountInfo = {}, gameAccounts = { { isGameBusy = true } } },
		true, "unfocused game does not set DND")
	matches({ type = "wow", connected = true, gameAccountInfo = { isGameAFK = true } }, true, "WoW friend uses its own flags")
	matches({ type = "wow", connected = true, afk = true }, false, "legacy WoW AFK remains supported")
	for _, game in ipairs({ secret, restricted, "invalid" }) do
		matches({ type = "bnet", connected = true, gameAccountInfo = game }, false, "invalid login cannot prove availability")
	end
	local dual = { type = "bnet", connected = true, isAFK = true, gameAccountInfo = { isGameBusy = true } }
	check(registry:EvaluateSettingsFilterAST(condition("status", "dnd"), dual), "DND has priority over AFK")
	local reads = 0
	local scalar = setmetatable({ type = "bnet", connected = true, isDND = true, isFavorite = true }, {
		__index = function(_, k) if k == "gameAccountInfo" then reads = reads + 1 end end,
	})
	check(registry:EvaluateSmartGroup(applyRule(group(condition("favorite", true))), scalar)
		and registry:EvaluateSmartGroup(applyRule(group(condition("dnd", true))), scalar)
		and reads == 0, "unrelated scalar or a positive account-level flag needs no login reads")
	registry:DeleteCustomQuickFilter(filterID)
end

plan = applyRule(group(condition("tagId", "tag_heal", "isnot")))
check(registry:EvaluateSmartGroup(plan, other), "negated tag is evaluated against readable data")
tagsVisible = false
check(not registry:EvaluateSmartGroup(plan, other), "hidden tags cannot pass a negative condition")
tagsVisible = true
main.characterName = "Paladin"
for _, predicate in ipairs({ condition("tag", "Tank", "contains"), condition("nickname", "Alias", "isnot"),
	condition("note", "Private", "isnot"), condition("battleTag", "Alias", "isnot"),
	condition("character", "Name", "isnot"), condition("group", "custom_raid", "isnot") }) do
	db.customGroups = { custom_raid = { name = "Raid Team" } }
	plan = assert(applyRule(group(predicate)))
	if predicate.field == "nickname" then check(plan.usesNickname, "nickname dependency") end
	check(registry:EvaluateSmartGroup(plan, main), "sensitive rule matches before masking: " .. predicate.field)
	BFL.StreamerMode.maskRealID = true
	check(not registry:EvaluateSmartGroup(plan, main), "sensitive field cannot reveal a match while names are masked")
	BFL.StreamerMode.maskRealID = false
	check(registry:EvaluateSmartGroup(plan, main), "masking does not poison later evaluations")
end
db.customGroups.custom_raid = nil
check(not registry:EvaluateSmartGroup(plan, main), "a missing group cannot satisfy a negated condition")
for _, dep in ipairs({ condition("mobile", false), condition("status", "online"), condition("multiAccount", true),
	condition("preset", "forever") }) do
	check(assert(applyRule(group(group(dep))), dep.field).usesGameAccounts, "nested secondary account dependency: " .. dep.field)
end
BFL.IsForever = true
plan = applyRule(group(condition("preset", "foreverruleset")))
check(plan.usesRuleset and plan.usesGameAccounts, "ruleset context is required for a ruleset preset")
BFL.IsForever = false
registry:InvalidateCaches()
check(not planFor(smartID), "unsupported preset cannot fall back to all")
plan = applyRule(online)
beforeText, beforeTooltip = textUpdates, tooltipUpdates
check(registry:UpdateCustomQuickFilter(smartID, { smartGroup = false }) and not registry:GetSmartGroupPlans()
	and not db.customQuickFilters[smartID].smartGroup and textUpdates == beforeText + 1 and tooltipUpdates == beforeTooltip + 1,
	"opting out removes only the Smart Group")
check(registry:UpdateCustomQuickFilter(smartID, { smartGroup = true }) and planFor(smartID), "group restored")
local removedID
function BFL.modules.Groups:RemoveSmartGroupState(ownerID) removedID = ownerID end
beforeText, beforeTooltip = textUpdates, tooltipUpdates
check(registry:DeleteCustomQuickFilter(smartID) and removedID == smartID and not registry:GetSmartGroupPlans()
	and not registry:EvaluateSmartGroup(plan, main) and textUpdates == beforeText + 1 and tooltipUpdates == beforeTooltip + 1,
	"deleting the hidden owner retires presentation and refreshes both broker views")

-- Validate the detached import before touching any live profile.
run("Modules/Database.lua")
run("BetterFriendlist_Settings/Utils/ProfileCodec.lua")
run("BetterFriendlist_Settings/Modules/ProfileTransfer.lua")
local importedID = "custom_filter_7"
local key = "smart:" .. importedID
local source = { name = "Hidden", smartGroup = true, ast = invite }
local profile = {
	exportVersion = 3, customGroups = {}, friendGroups = { wow_A = { key } },
	customQuickFilters = { [importedID] = source }, quickFilterVisibility = { [importedID] = false },
	groupOrder = { key, key, "smart:missing", "nogroup" }, groupStates = { [key] = true },
	groupColors = { [key] = { r = 1, g = 0, b = 0, a = 0.5 } },
	groupCountColors = { [key] = { r = 0, g = 1, b = 0, a = 0 } },
	groupArrowColors = { [key] = { r = 0, g = 0, b = 1, a = 1 } },
	groupHeaderBackgrounds = { [key] = { r = 0, g = 1, b = 0, a = 1 } },
}
local function stage() return BFL.modules.DB:PrepareImportedProfile(profile) end
BFL.IsMainline = false
local staged = assert(stage())
check(staged.customQuickFilters[importedID].smartGroup and not staged.quickFilterVisibility[importedID]
	and staged.groupOrder[1] == key and staged.groupOrder[2] == "nogroup" and #staged.groupOrder == 2
	and staged.groupStates[key] and staged.groupHeaderBackgrounds[key].g == 1 and not staged.friendGroups.wow_A,
	"unsupported client keeps the definition and presentation without manual assignments")
check(staged.groupColors[key].a == 0.5 and staged.groupCountColors[key].a == 0 and staged.groupArrowColors[key].b == 1,
	"import preserves independent Smart Group colors and opacity")
BFL.IsMainline = true
profile.customGroups[key] = { name = "Collision" }
check(not stage(), "a static group cannot claim a Smart Group key")
profile.customGroups[key] = nil
source.smartGroup = "true"
check(not stage(), "a non-boolean Smart Group preference must fail import")
source.smartGroup = true
for _, bad in ipairs({ group(), group(group()), condition("online", 1), condition("noSuchField", true),
	condition("lastOnline", { 90, 2 }, "between"), condition("favorite", true, "gt"), condition("group", key),
	condition("preset", "not-a-filter"), group(nested), wide }) do
	source.ast = bad
	check(not stage(), "malformed Smart Group rejected before normalization")
end
io.write(("[OK] QuickFilter draft smoke: %d assertions\n"):format(assertions))
