local _, namespace = ...
local BFL = namespace.BFL
local Changelog = BFL:GetModule("Changelog")
local L = BFL.L

local CHANGELOG_TEXT = [[# Changelog

All notable changes to BetterFriendlist will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [DRAFT]

Build a QuickFilter, preview who matches and turn it into a Smart Group. BetterFriendlist also uses less memory at login and explains when a filter hides friends. Please let me know what works for you and where you run into trouble.

### All WoW Versions

#### Added

- **QuickFilters** - With Beta Features on, open Filters & sorting to start from a template or build your own filter. Check which sample friends match, see why others are excluded and apply or discard your changes.
- **Smart Groups** - Select "Also show as Smart Group" in the QuickFilter editor to group matching friends automatically. You can hide the filter from the menu, reorder the group or right-click its header to edit the rules. Your manual group assignments stay unchanged.
- **Show Your Character** - Turn this on in Friends List display options to see your own character in a regular row above your groups. Your row shows details like your level, zone and WoW Forever ruleset while keeping the friend count the same.
- **Groups** - In Order & colors, click the last color swatch on a group's row to set its header background in List and Table. Right-click it to restore the theme or tag color.

#### Improved

- **Friends** - See how many filters and tags are active and clear them together. If a visibility setting hides matching friends, you can show them once. Broker tooltips distinguish filter matches from friends online.
- **Selection** - When you select several friends, you can see the count, available actions and how many can be invited. You can open pending requests even if you normally hide that tab.
- **Settings** - Help takes you to the controls for missing friends, sorting and Streamer Mode. Mark new items on the current page as read without changing their values. Long labels and raid shortcuts adapt to the space available.
- **Tags** - Compare your tag on light and dark rows, choose a contrasting text color and see why a tag is hidden in tooltips or the broker.
- **Notes and backups** - Check how many notes a cleanup will change and what a profile import will replace or keep. You can cancel a private note edit or undo a pending deletion before saving.
- **Privacy** - Hiding the Streamer Mode button keeps your protection setting. Turning off Global Sync stops pending changes. You can review whether removing a saved friend will also remove them from your friends list.
- **Ignore list** - Confirm who to unblock. If you use both Global Ignore List and EnhanceQoL, the globe opens a menu with both choices.
- **Who and Guild** - See how many searches will be deleted before clearing history. You can find guild members by their displayed nicknames.
- **Raid** - Choose between similar names in Auto Raid Assist and browse all saved targets. Raid Tools waits for rank changes before reporting promotions and keeps your damage balancing preference when no meter is available.
- **Performance** - BetterFriendlist loads windows, tools and skins when needed, so you'll see more BetterFriendlist entries in the AddOns list. It also skips unnecessary friends list updates, reuses menu and Settings controls, and frees up memory when you close a window or leave a tab.
- **AddOns** - If WoW can't load part of BetterFriendlist when you open it, you'll see the reason in chat when available.
- **Friend Local Time** - With Show Friend Local Time enabled, right-click a friend and choose Set Local Time. Search for a city to follow daylight saving time automatically, set a fixed UTC offset or share a time by copying and pasting it.

#### Fixed

- **Friends** - If a friend appeared in several groups, their name could stay highlighted in one group after you selected someone else.
- **Guild** - Two members could appear selected at the same time after the guild roster changed order.
- **Auto Raid Assist** - Selected players can receive assist inside raid instances outside combat, even if their names take a moment to load.
- **Streamer Mode** - The Note Cleanup Wizard, note backups and Auto Raid Assist could reveal a friend's Real ID name or full BattleTag in rows and search results.

### WoW Retail & WoW Forever

#### Added

- **Invitable** - Choose Invitable in the filter menu to show online friends with a character you can invite. BetterFriendlist also checks other characters logged in on the same Battle.net account.
- **Column Font** - Right-click a table header and choose Column Font to set the font, size, effects or color for that column. You can shrink long notes while keeping character names easy to read.
- **Table** - Double-click a column edge or use its right-click menu to fit the width to its contents. Turn on Automatic Column Width to keep it fitted as the rows change.
- **Table** - Show or hide individual column labels in Settings or by right-clicking a column header. You can still sort, move and resize columns with hidden labels.

#### Improved

- **Table** - The header menu separates actions for one column from actions for the entire table. Resetting all widths and automatic sizing asks for confirmation.
- **Recent Allies and Recruit A Friend** - Clear a search that found no matches directly from the empty list. Quick Join tells you when combat blocks a request.
- **Ruleset** - When WoW provides a ruleset name for a Battle.net friend, you'll see it separately from their zone in the friends list, Table, tooltips and broker. Ruleset groups, search and filters now recognize WoW Forever Hardcore.

#### Compatibility

- **Battle.net party invites** - When WoW reports ruleset compatibility, you can invite an eligible character even if another character on the same Battle.net account uses an incompatible ruleset.
- **Name masking** - BetterFriendlist follows WoW's settings for hiding your BattleTag and your friends' BattleTags and Real ID names. You can still use BetterFriendlist's Streamer Mode for extra privacy.

#### Fixed

- **Table** - Name sorting uses the short BattleTag when WoW provides a Real ID name that can only be displayed.
- **Table** - When choosing a character to invite, you could lose the game icon or the reason you couldn't invite them while Battle.net was updating.
- **Friend Requests** - If WoW can't open the confirmation for a Title Friend or BattleTag request, BetterFriendlist leaves the request unsent.

### WoW Retail

#### Added

- **Similar names** - In WoW 12.2, if your friends list search finds nothing, it labels similar names as suggestions. You can turn this off in the filter menu.
- **Recent Allies** - In WoW 12.2, right-click an eligible online ally to request a BattleTag friendship. WoW asks you to confirm before sending the request.

#### Improved

- **Copy Links** - In WoW 12.2, you can select and copy links, BattleTags and shared times without accidentally changing the text.

#### Fixed

- **Friend Tooltip** - Hovering over a friend playing WoW Forever now shows the localized name of their Skyborne race.

#### Compatibility

- **Contacts** - In WoW 12.2, the Battle.net broadcast editor is hidden and the classic friend tooltip works without the old broadcast section.

## [3.2.9]        - 2026-12-24

Select multiple friends to manage their groups and tags together. This update also fixes issues with invites, right-click menus, and moving players between raid groups.

### All WoW Versions

#### Added

- **Friends** - You can now select multiple friends with Ctrl-click or select a range with Shift-click. Right-click your selection to invite friends, manage their groups or assign tags.

#### Fixed

- **Friends** - Fixed a bug that could prevent you from inviting a friend to your group using the Invite button or the right-click menu.
- **Friends** - After scrolling, you could sometimes have to click a friend twice to select them. You can now select them on the first click.
- **Friends** - Whisper, Add to Favorites and Remove Friend could stop working while Battle.net was still loading a friend's details.
- **Friends** - Hovering over a character you just removed could show another friend's tooltip or cause a Lua error.
- **Streamer Mode** - The right-click menu could still show a friend’s tags when you had chosen to hide them in Streamer Mode.
- **Groups** - Inviting a whole group could skip friends with similar names or try to invite the wrong character when a friend was playing on multiple accounts.
- **Friend Requests** - If the list changed, you could decline the wrong request or open the report window for the wrong player.
- **Who** - After sorting or refreshing the results, Invite and Add Friend could target a different player than the one highlighted.
- **Raid** - Entering combat while dragging a raid member could leave tooltips and right-click menus unresponsive after combat ended.
- **Raid** - Moving several players at once could fail with a “not enough space” message if one of them was already in the destination group.
- **Raid** - If the raid roster changed while you were dragging a player, you could move or swap the wrong raid member.
- **Auto Raid Assist** - If Battle.net hadn’t loaded a friend’s realm yet, a player with the same name on another realm could get raid assist by mistake.

### WoW Retail & WoW Forever

#### Fixed

- **Recent Allies** - After scrolling, you could sometimes have to click twice to see a player's activity history. It now opens on the first click.
- **Quick Join** - After scrolling, clicking a Quick Join notification could highlight the wrong group.
- **Friend Tags** - Changing a Battle.net tag could remove other tags added while the right-click menu was open.

## [3.2.8]        - 2026-12-21

### WoW Retail & WoW Forever

#### Fixed

- **Who** - Fixed a bug where Whisper could stop opening chat after you picked a few different players.

## [3.2.7]        - 2026-12-19

### All WoW Versions

#### Fixed

- **Friends** - Fixed a bug that could leave your whole friends list empty if Battle.net couldn't load one friend. Your other friends now show up after a short wait.

## [3.2.6]        - 2026-12-18

Keep track of the characters your Title Friends play in WoW Forever.

### WoW Forever

#### Added
- **Known Characters** - Turn on Observe friends' characters to remember WoW characters you see your Title Friends play, as well as those of your Battle.net friends. Title Friends need a working BetterFriendlist friend link.
- **Title Friends** - Turn on Show Title Friend account names to display the name you originally added, using the same display format as Battle.net friends. The option starts off.

## [3.2.5]        - 2026-12-16

This update improves compatibility with WoW's Social and Guild shortcuts.

### All WoW Versions

#### Fixed

- **Social Shortcut** - Manage your shortcut under Social in WoW's key bindings. BetterFriendlist moves its old shortcut there and offers to recover it if WoW no longer has it assigned.

### WoW Classic

#### Fixed

- **Guild Window** - The Guild shortcut could open your friends list. A one-time notice explains how BetterFriendlist keeps Blizzard's separate Guild window available, even if you already used it.
- **Settings** - The Settings window now fits the space around your friends list, keeping the close button and resize handle on screen.

## [3.2.4]        - 2026-12-09

This update fixes Lua errors in Table and Global Sync and reduces memory use while the friends search is open.

### WoW Retail

#### Improved
- **Talebound** - Friends playing Talebound show a WoW icon tinted in the Traveler class color.

### WoW Retail & WoW Forever

#### Fixed
- **Friends Search** - Fixed spikes in memory use when Battle.net refreshed your friends while a search was open.
- **Table** - Fixed a Lua error when wrapping was enabled for the Tags column.

### All WoW Versions

#### Fixed
- **Global Sync** - Fixed a Lua error in the sync list when removing a character friend with Enable Deletion turned on or saving a note for a friend on your character's list.

## [3.2.3]        - 2026-12-08

See Raider.IO and Warcraft Logs details again when you hover a friend in Modern or Table.

### WoW Retail & WoW Forever

#### Fixed
- **Friend Tooltip** - Restored Raider.IO and Archon Tooltip support in Modern and Table. With the corresponding addons installed, the tooltip shows Mythic+ scores, best runs and timed runs, plus raid progress, kill totals and available parses by specialization.

## [3.2.2]        - 2026-12-07

### All WoW Versions

#### Fixed
- **Raid Menu and Shortcuts** - Fixed broken raid right-clicks and shortcuts, including Set Main Tank and Set Main Assist. Blizzard's raid menu opens again over names, role icons, and rank icons.

## [3.2.1]        - 2026-12-03

See which Forever rulesets your friends are playing on, including when their Battle.net status is in Chinese or Korean.

### WoW Retail

#### Added
- **Ruleset Groups** - Turn on Show Ruleset Groups under Groups & Filters > Groups to group online Forever friends by Normal, PvP, RP, or RP-PvP.

### All WoW Versions

#### Fixed
- **Forever Ruleset Display** - The friends list recognizes Forever rulesets in Chinese and Korean Battle.net statuses.

## [3.2.0]        - 2026-12-01

This is a big update for BetterFriendlist, with a new Table view, two new themes, and more control over how you group your friends. If you run into a bug, have a suggestion, or just want to share how the update feels in game, I'd love to hear from you.

### WoW Retail & WoW Forever

#### Added
- **Table** - Pick Table under Interface Style to put Friends and Recent Allies in sortable tables. Choose which columns each tab shows, move or resize them, or add your own.
- **Saved Views** - Save named table layouts for Friends and Recent Allies, with their columns, widths, and sort order. Open them from Table settings or by right-clicking a column heading.
- **Atrocity** - If you use atrocityEssentials, choose Atrocity under Appearance > Theme to match its colors and window style. If atrocityEssentials is already skinning BetterFriendlist, turn that skin off in /aes under Blizzard Skinning > Frame Skins > Addon Skins, then reload the UI.
- **MSUF** - When the MSUF Suite skin is active, BetterFriendlist uses it automatically unless you've picked another theme. With MSUF's window controls enabled, you can minimize or maximize an undocked Modern or Table window and still reach its side tabs.
- **Class Icon Style** - If you use JiberishUI Icons, pick a style in Display Options or Table to change class icons across BetterFriendlist, including in Who, Guild, Raid, and the broker tooltips. More icon packs will follow, so let me know if there's one you'd like to see.

#### Improved
- **Friend Tooltip** - In Modern and Table, notes, tags, and other characters have their own sections when you hover over a friend. You can switch back with Use the classic friend tooltip in Display Options.
- **Multi-Account Info** - Modern shows a separate icon for each game a friend has open. With Show Multi-Account Badge enabled, each icon shows a count when they're online on more than one account in that game.

#### Fixed
- **Friend Menus** - Right-clicking a friend on another realm keeps their realm in the name, so friends with the same name open the right menu.
- **Raid Roster** - In Legacy with Simple Mode off, the portrait no longer covers the Assist All checkbox.

### All WoW Versions

#### Added
- **Window Lock** - Click the padlock to lock or unlock the friends window. Once unlocked, drag the bottom-right corner to resize it. You can hide the padlock under Appearance.
- **Group Priority** - In Groups & Filters > Groups, drag groups, tag sections, or individual tags into the order you want. Turn on Show Each Friend in Their Highest Group to show a friend only in the first group they belong to.

#### Improved
- **Streamer Mode** - Real ID names are masked while character names, game details, active accounts, and Recent Allies activity stay visible. Your custom text fills the available space in the Battle.net bar and the copy button returns when you turn Streamer Mode off.
- **Talebound** - See when a friend is playing Talebound in the friends list and tooltips when Battle.net shows their activity. The label also appears in Table and in the game account picker where available.
- **Known Characters** - Find friends by a remembered character name even when they're offline, or mark one of those characters as their main. With automatic tracking on, BetterFriendlist can remember several characters online at once, along with details like class, level, and last known zone.
- **Group Counts** - Groups that only show online friends, such as In-Game, now show a single count. Searches and filters can still show how many friends match.

#### Fixed
- **Hide Empty Groups** - WoW Only and Offline Only now keep groups with matching offline friends. The detailed broker tooltip also includes offline character friends when you use WoW Only.
- **Custom Friend Formats** - The `%game%` field now says World of Warcraft for online character friends and Battle.net friends playing WoW.
- **Show Faction Background** - Alliance and Horde backgrounds now show with ElvUI and with the Dark and Custom themes in Legacy.

### WoW Forever

#### Added
- **Ruleset Groups** - Turn on Show Ruleset Groups to split online Forever friends into Normal, PvP, RP, and RP-PvP groups. You can rename, recolor, and reorder these groups even when they're empty.

---

*Older versions archived. Full history available in git.*
]]

local function StripEmojis(text)
	-- 1. Replace specific symbols
	text = text:gsub("→", ">")

	-- 2. Remove known emojis
	local emojis = {
		"🚀",
		"⚡",
		"🔗",
		"🔌",
		"🎯",
		"🔔",
		"🐛",
		"🔧",
		"✨",
		"📝",
		"🌍",
		"🎮",
		"📨",
		"🛡️",
		"📊",
		"🎉",
		"🎨",
		"📋",
		"✅",
	}
	for _, emoji in ipairs(emojis) do
		text = text:gsub(emoji, "")
	end

	-- 3. Catch-all for 4-byte characters (Generic Emoji range)
	text = text:gsub("[\240-\247][\128-\191][\128-\191][\128-\191]", "")

	return text
end

local function CleanLine(line)
	-- Remove comments
	line = line:gsub("/%*.-%*/", "")
	-- Remove emojis
	line = StripEmojis(line)
	-- Remove backticks
	line = line:gsub("`", "")
	-- Trim whitespace
	return line:gsub("^%s+", "")
end

local function FormatInline(text)
	-- Bold **text**
	text = text:gsub("%*%*(.-)%*%*", "|cffffffff%1|r")
	-- Links
	text = text:gsub("%[(.-)%]%((.-)%)", "|cff66bbff%1|r")
	return text
end

local function ParseChangelog(text, currentVersion)
	local entries = {}
	local currentEntry = nil

	for line in text:gmatch("[^\r\n]+") do
		-- Match version and date with flexible whitespace handling
		local version, date = line:match("^## %[(.-)%]%s*-%s*(.+)")

		-- Fallback for entries with just version (like future unreleased notes)
		-- Although the previous code required date, sometimes [Unreleased] has no date
		if not version then
			version = line:match("^## %[(.-)%]%s*$")
			date = ""
		end

		if version then
			date = date:match("^%s*(.-)%s*$")
			local isDraft = date == ""
			if (version == "DRAFT" or version == "Unreleased") and currentVersion then
				version = currentVersion
			end
			if date == "" then
				date = L.SETTINGS_CENTER_CHANGELOG_DRAFT or "Draft"
			end

			if currentEntry then
				table.insert(entries, currentEntry)
			end
			currentEntry = {
				version = version,
				date = date,
				isDraft = isDraft,
				blocks = {},
			}
		elseif currentEntry then
			local cleanLine = CleanLine(line)
			if cleanLine ~= "" then
				-- Determine block type
				if cleanLine:match("^# ") then
					table.insert(currentEntry.blocks, {
						type = "h1",
						content = FormatInline(cleanLine:gsub("^# ", "")),
					})
				elseif cleanLine:match("^#### ") then
					table.insert(currentEntry.blocks, {
						type = "h4",
						content = FormatInline(cleanLine:gsub("^#### ", "")),
					})
				elseif cleanLine:match("^### ") then
					table.insert(currentEntry.blocks, {
						type = "h3",
						content = FormatInline(cleanLine:gsub("^### ", "")),
					})
				elseif cleanLine:match("^%- ") then
					table.insert(currentEntry.blocks, {
						type = "list_item",
						content = FormatInline(cleanLine:gsub("^%- ", "")),
					})
				elseif cleanLine:match("^%-%-%-") or cleanLine:match("^%*%*%*") or cleanLine:match("^___") then
					table.insert(currentEntry.blocks, {
						type = "separator",
					})
				else
					table.insert(currentEntry.blocks, {
						type = "text",
						content = FormatInline(cleanLine),
					})
				end
			end
		end
	end

	if currentEntry then
		table.insert(entries, currentEntry)
	end

	return entries
end

function Changelog:ReadReleaseNotes()
	return ParseChangelog(CHANGELOG_TEXT, BFL.VERSION)
end
