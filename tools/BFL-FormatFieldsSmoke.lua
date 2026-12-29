-- lua tools/BFL-FormatFieldsSmoke.lua <repo>
-- Production field extraction from all translated descriptions, without a profile or clipboard.
local root, checks = arg[1] or ".", 0
local BFL = { modules = {}, UI = { CONSTANTS = {} }, L = {} }
local env = setmetatable({ BFL_LOCALE_ENUS = {} }, { __index = _G })
setmetatable(BFL.L, { __index = env.BFL_LOCALE_ENUS })
env.BFL_LOCALE = BFL.L
function BFL:RegisterModule(name, value) self.modules[name] = value; return value end
function BFL:GetModule(name) return self.modules[name] end
function BFL:RegisterLocale(_, load) load() end
local function Load(file) return assert(loadfile(root .. "/" .. file, "t", env))("BetterFriendlist", BFL) end
Load("Locales/enUS.lua")
Load("Modules/Settings.lua")
Load("BetterFriendlist_Settings/Modules/SettingsTabs.lua")
Load("BetterFriendlist_Settings/Modules/GeneralSettingsTab.lua")
Load("Data/TableColumns.lua")
Load("BetterFriendlist_Settings/Modules/TableSettings.lua")
local settings = BFL.modules.Settings
local function check(value, message) checks = checks + 1; assert(value, message) end
-- Exercise the real table picker and draft callbacks without creating frames.
local model = BFL:RegisterModule("TableView", { editorView = "friends", draft = {} })
function model:FieldOrder(view) return BFL.TableFieldOrder[view] end
function model:Label(id) return id end
function model:Draft() return self.draft end
local controls = {}
local function Ignore() end
for index = 1, math.huge do
	local key, register = debug.getupvalue(BFL.modules.TableSettings.CreateControls, index)
	if not key then break end
	if key == "RegisterControls" then
		register({ RegisterControl = Ignore }, setmetatable({
			dropdown = function(_, data) controls[data.id] = data end,
		}, { __index = function() return Ignore end }))
		break
	end
end
local picker, view = assert(controls["table.token"]), assert(controls["table.view"])
local options = picker.listFunc()
check(options.game and options.activity, "Missing game or activity in the Friends table")
picker.setValue("game")
picker.setValue("activity")
check(model.draft.format == "%game%%activity%", "Table insertion changed the tokens")
view.setValue("recent_allies")
options = picker.listFunc()
check(not options.game and not options.activity and options[picker.getValue()], "Friends fields leaked into Recent Allies")

for _, locale in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW" }) do
	for key in pairs(BFL.L) do BFL.L[key] = nil end
	if locale ~= "enUS" then Load("Locales/" .. locale .. ".lua") end
	view.setValue("friends")
	check(picker.getDescription():find(BFL.L.SETTINGS_FORMAT_GAME_TOKENS, 1, true), locale .. " missing table field help")
	view.setValue("recent_allies")
	check(picker.getDescription() == BFL.L.TABLE_FORMAT_HELP, locale .. " unsupported table field help in Recent Allies")
	check(BFL.L.NOTIF_TEXT_HELP:find("%game%", 1, true) and BFL.L.NOTIF_TEXT_HELP:find("%activity%", 1, true),
		locale .. " missing notification example")
	for _, forever in ipairs({ false, true }) do
		BFL.IsForever = forever
		BFL.IsMainline = true
		local presence = {}
		for _, group in ipairs({ false, true }) do
			settings.editingQuickJoinLines = group
			local tokens = {}
			for _, field in ipairs(settings:GetFormatFields("toast")) do
				check(type(field.description) == "string" and field.description ~= "", locale .. " missing toast field description")
				tokens[#tokens + 1] = field.token
				if not group then presence[field.token] = field.description end
				if group and field.token == "%activity%" then
					check(field.description == BFL.L.LFG_ACTIVITY and field.description ~= presence[field.token],
						locale .. " Quick Join activity should describe LFG")
				end
			end
			local expected = group and "%default% %name% %activity% %queue% %roles% %status%"
				or "%default% %name% %status% %character% %game% %activity% %summary% %detail%"
			check(table.concat(tokens, " ") == expected, locale .. " mixed notification format fields")
		end
		BFL.IsMainline = false
		local classic = settings:GetFormatFields("toast")
		check(classic[4].token == "%character%" and classic[6].description == presence["%activity%"], "Quick Join fields on Classic")
		settings.editingQuickJoinLines = nil
		local name, info = settings:GetFormatFields(false), settings:GetFormatFields(true)
		check(#name == (forever and 12 or 11), locale .. " has incomplete name fields")
		check(#info == (forever and 17 or 16), locale .. " has incomplete info fields")
		for _, fields in ipairs({ name, info }) do
			local seen = {}
			for _, field in ipairs(fields) do
				check(field.token:match("^%%[a-z]+%%$") and not seen[field.token], "Invalid or duplicated copy token")
				check(field.description ~= "" and not field.description:find("|c", 1, true), "Missing or colored field description")
				seen[field.token] = field.description
			end
			check((seen["%ruleset%"] ~= nil) == forever, "Ruleset field is shown on the wrong client")
			check(seen["%game%"] == presence["%game%"] and seen["%activity%"] == presence["%activity%"],
				locale .. " friends and notifications disagree on game and activity")
		end
		local extra = {}; for _, field in ipairs(info) do extra[field.token] = true end
		check(extra["%accounts%"] and extra["%games%"] and extra["%statusonline%"], locale .. " is missing info-only fields")
	end
end
io.write(string.format("PASS: format references in all 11 locales, ordinary and Forever (%d checks)\n", checks))
