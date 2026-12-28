local _, BFL = ...

-- Stable field IDs are shared by the renderer, editor and saved layouts.
BFL.TableFields = {
	status = { key = "FILTER_BUILDER_FIELD_STATUS", width = 64, min = 54, numeric = true },
	name = { key = "SORT_NAME", width = 150, min = 90 },
	nickname = { key = "FILTER_BUILDER_FIELD_NICKNAME", width = 125, min = 85 },
	character = { key = "FILTER_BUILDER_FIELD_CHARACTER", width = 130, min = 80 },
	level = { key = "SORT_LEVEL", width = 48, min = 42, numeric = true },
	class = { key = "SORT_CLASS", width = 54, min = 46, iconOnly = true, expand = false },
	zone = { key = "SORT_ZONE", width = 155, min = 90 },
	game = { key = "SORT_GAME", width = 95, min = 70 },
	realm = { key = "SORT_REALM", width = 110, min = 75 },
	ruleset = { key = "BROKER_COLUMN_RULESET", width = 110, min = 75 },
	faction = { key = "SORT_FACTION", width = 62, min = 52, iconOnly = true, expand = false },
	note = { key = "FILTER_BUILDER_FIELD_NOTE", width = 160, min = 90 },
	charspecs = { key = "KC_CHARACTER_SPECS", width = 185, min = 100 },
	accountspecs = { key = "KC_ACCOUNT_SPECS", width = 220, min = 100 },
	accountroles = { key = "KC_ACCOUNT_ROLES", width = 165, min = 95 },
	tags = { key = "FRIEND_TAGS_TITLE", width = 130, min = 80 },
	lastonline = { key = "FILTER_BUILDER_FIELD_LAST_ONLINE", width = 110, min = 85, numeric = true },
	favorite = { key = "FILTER_BUILDER_FIELD_FAVORITE", width = 76, min = 60, numeric = true, iconOnly = true },
	accountdetails = { key = "FILTER_BUILDER_FIELD_MULTI_ACCOUNT", width = 80, min = 50, iconOnly = true, expand = false },
	interaction = { key = "TABLE_INTERACTION", width = 180, min = 110 },
	interactiontime = { key = "TABLE_INTERACTION_TIME", width = 130, min = 90, numeric = true },
	pin = { key = "TABLE_PIN", width = 80, min = 65 },
	pinexpiration = { key = "TABLE_PIN_EXPIRATION", width = 110, min = 80, numeric = true },
	request = { key = "TABLE_REQUEST", width = 100, min = 80 },
}
BFL.TableFieldOrder = {
	friends = { "status", "name", "character", "level", "class", "zone", "game", "realm", "faction", "note", "tags", "lastonline", "favorite", "accountdetails", "nickname", "charspecs", "accountspecs", "accountroles" },
	recent_allies = { "status", "name", "level", "class", "zone", "interaction", "realm", "note", "interactiontime", "pin", "pinexpiration", "request" },
}
