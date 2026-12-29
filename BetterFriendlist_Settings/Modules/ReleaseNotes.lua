local _, namespace = ...
local BFL = namespace.BFL
local Changelog = BFL:GetModule("Changelog")
local L = BFL.L

local CHANGELOG_TEXT = [[# Changelog

All notable changes to BetterFriendlist will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [3.3.0-beta2]        - 2026-12-29

Customize your Battle.net alerts and keep track of which friends can tank, heal or deal damage. This beta also includes plenty of bug fixes. Give it a try and let me know what you think!

### All WoW Versions

#### Added

- **Known characters** - Manage a friend's characters and mark their preferred specs in the new Known characters window. On WoW Forever, Classic Era and Anniversary, pick one or more roles per character (Tank, Healer or Damage). The preferred spec star and spec colors aren't available there.
- **Battle.net notifications** - Choose Blizzard (the default), BetterFriendlist or Off separately for online and offline alerts. BetterFriendlist alerts work even when WoW's pop-ups are off.
- **Notification style and sounds** - Customize and preview your alerts under Settings > Friendlist > Notifications. Choose your own text, colors and sounds. Sounds are off by default.
- **Game names and activity** - %game% now shows the game title in your language. Use %activity% to show what a friend is doing. Streamer Mode and name masking hide their activity.

#### Improved

- **Known characters** - Unlinking a character no longer stops automatic tracking for that friend's other characters.
- **Private Notes** - BetterFriendlist now archives older notes it can't safely match to a Battle.net friend. Full backups include these notes, and the import preview tells you how many are archived.
- **Import Settings** - You can no longer import a profile while cleaning up or restoring notes.
- **Settings** - BetterFriendlist can now recover from more damaged group, filter and tag settings at login.

#### Fixed

- **Settings** - Opening Settings before your friends list could cause an error. Detached Settings now open independently.
- **Show your character** - Enabling this option could break the preview. Turning it off removes your row even if you've pinned the help panel.
- **Settings** - Whisper Click and Favorite Icon no longer stay grayed out after you enable them.
- **Dynamic Tag Groups** - Changing your group settings could leave the contact filter and group priority options disabled.
- **Settings Search** - Searching for ElvUI no longer shows a removed setting.
- **Name Formatting** - Pressing Escape no longer undoes a change you saved with Enter.
- **Name Formatting** - Restoring the default format no longer brings back your old format after a reload.
- **Name Formatting** - A friend's level or zone could stop updating in custom names. Hide Max Level now works there too.
- **Name Formatting** - Fixed a bug that could leave out a WoW friend's character name or show their realm twice.
- **Nicknames** - Nicknames now update immediately after importing a profile or undoing an import.
- **Show Mobile as AFK** - The Battle.net desktop app is no longer mistaken for the mobile app.
- **Search** - Fixed an issue where searching by note could miss WoW friends.
- **Migrate from FriendGroups** - Pressing Escape now cancels the migration instead of starting it.
- **Note Cleanup Wizard** - The wizard now saves only the changes you confirmed.
- **Private Notes** - With Private Notes turned off, hovering over a friend no longer saves their contact details.
- **Private Notes and Friend Tags** - Long note previews and tag names no longer cut off part of a character.
- **Friend Tags** - The editor now correctly explains that the Basic broker tooltip only shows a tag count.
- **Global Sync** - The remove button could stop working after your friends list refreshed.
- **Global Sync** - Characters sharing a former friend's name no longer inherit their notes or get removed by mistake.
- **Import Settings** - Importing new Global Sync data now cancels pending sync changes. Previously opened note editors can no longer overwrite imported notes.
- **Streamer Mode** - Real ID names are now hidden immediately, even while your friends list refreshes. Friend tooltips no longer reveal notes or broadcasts.
- **Switch Game Account** - Switching accounts no longer hides other online characters from the tooltip or replaces an online character with an offline one.
- **Group invitations** - Choosing a character no longer turns a request to join their group into an invitation.
- **Groups** - Collapsing one group no longer clears your selection in another.
- **Accordion Groups** - Opening a tag group now closes the group you had open.
- **Groups** - A new group could inherit the colors, position or collapsed state of a group you'd deleted.
- **Recently Added** - Your first WoW friend could be missing from the group even when WoW confirmed the addition by name.
- **Recently Added** - The 14-day filter now includes friends who have already dropped out of the group.
- **QuickFilters and Smart Groups** - Guild and WoW client filters could miss matching WoW friends.
- **Tag Source** - Friends with both Blizzard and custom tags now match either source.
- **Sorting** - Reversing the Favorite sort now puts favorites at the bottom of the list.
- **Secondary Sort** - Your second sort option now breaks ties between friends with the same status.
- **Custom Sorter** - The two name options are now labeled "Name (A-Z)" and "Display name (A-Z)".
- **Raid Shortcuts** - Changing a shortcut before opening the Raid tab could cause an error.
- **Raid Shortcuts** - Main Tank and Main Assist shortcuts now work with two modifier keys.
- **Sort Raid** - Combat could leave players stuck in a temporary group. Sorting can now resume if the raid lineup hasn't changed.
- **Sort Raid** - A delayed raid update no longer causes an error during sorting.
- **Raid Tools** - Fixed a bug that could leave someone out when you split a raid. If there isn't room for both halves, nobody moves.
- **Ready Check** - Starting another ready check no longer clears the new results.
- **Ready Check** - Players with the same name no longer show each other's responses.
- **Friends Broker** - Filters now tell Retail and Forever apart and count friends playing WoW even if they're also on mobile.
- **Friends Broker** - The tooltip now respects tag filters and includes online friends listed after offline favorites.
- **Broker Tooltips** - Large text no longer overlaps the hints in the Friends and Guild tooltips.
- **Broker Tooltips** - The left-click hint now shows the action you chose.
- **Broker Tooltips** - Clicking a group header now expands or collapses the group correctly.
- **Guild Broker** - You can now whisper a guildmate even if they're not on your friends list.
- **Guild Broker** - Collapsing all groups no longer makes the tooltip say nobody is online.
- **Guild Broker** - Hiding all columns now shows guildmates' names instead of blank rows.
- **Guild Broker** - Professions visible in the Guild tab could be missing from the tooltip.
- **Guild Broker** - "Show Icon" now works even if you're not in a guild.
- **Who** - On non-English clients, picking a race could hide valid class choices.
- **Guild** - Recipe tooltips now appear in your language.

### WoW Retail & WoW Forever

#### Added

- **Quick Join notifications** - Give Quick Join alerts their own look and sound. Click an alert to view the group without applying.
- **Table** - On Retail, add Character specs, Account specs and Account roles to your friends list. On WoW Forever, choose Character roles and Account roles.

#### Fixed

- **Friend Info Formatting** - Switching from Table back to Modern no longer leaves the formatting controls disabled.
- **Interface Style** - The NEW badge could cover the dropdown arrow after you toggled Simple Mode.
- **Interface Style** - Hovering over Modern could cause an error on unsupported clients.
- **Recent Allies** - Group headings now use your theme's accent color.
- **Friend Requests** - Requests without a date no longer appear decades old. New requests now show how recently they arrived.
- **Quick Join** - Raid Finder groups no longer appear with a dungeon icon.
- **Quick Join** - A new listing from the same group could show the previous activity.
- **Quick Join** - Groups that disappear while the tab is closed no longer stay selected.
- **Friend Tooltip** - Friends on your faction no longer trigger an incorrect warning that you can't play together.

### WoW Retail

#### Fixed

- **House visits** - Scrolling or collapsing a group no longer leaves the visit button pointing to the wrong house.

### WoW Forever

#### Improved

- **Private Notes** - You can save private notes for Title Friends without a BattleTag if BetterFriendlist can verify the friend link.

#### Fixed

- **Note Cleanup Wizard** - A successful backup could look incomplete. The total now excludes Title Friends whose notes are managed separately.
- **Guild** - The roster now keeps character surnames and recognizes your own character.

### WoW Classic

#### Fixed

- **Compact Mode** - You can now scroll to the end of long friends lists.
- **Group invitations** - The invite button is now disabled for Battle.net friends playing on the opposite faction.
- **Who** - In Burning Crusade and Wrath, the race filter no longer lists races from later expansions.

## [3.3.0-beta1]        - 2026-12-25

Turn a QuickFilter into a Smart Group, see your own character above your friends and use less memory at login. Please send me your feedback, suggestions and bug reports.

### All WoW Versions

#### Added

- **QuickFilters** - Turn on "Enable Beta Features" under Advanced, then open Groups & Filters > Filters & sorting. Start with a template or your own rules and preview which sample friends match and why.
- **Smart Groups** - Select "Also show as Smart Group" in the QuickFilter editor to group matches automatically without changing your manual groups. Right-click the group header to edit its rules even if you hide the filter from the menu.
- **Show your character** - Under Friendlist > Display Options, add your own row above your groups without changing the friend count. Your row can show your level and zone, plus your realm on Retail and Classic or your ruleset on WoW Forever.
- **Group Header Background** - In Groups & Filters > Order & colors, click the last color swatch to change a group's background or right-click to restore it. Smart Groups use the same gold as regular groups, with separate colors for the name, count and arrow.

#### Improved

- **Group options** - Create groups, choose when they expand and set your default filter and sorting under Groups & Filters > Group options.
- **Friends** - See how many filters and tags are active and clear them with "Reset filters and tags". Click "Show once" to reveal matches hidden by group settings.
- **Data Broker** - The tooltip shows filter matches separately from the total number online.
- **Selection** - Select several friends to see available actions and how many you can invite.
- **Settings** - Help links directly to settings for missing friends, sorting and Streamer Mode. You can mark new items on one page as read.
- **Settings** - Pages with text-only help leave more room for controls. Long labels and raid shortcuts adapt to the window width.
- **Friend Tags** - Preview tags on light and dark backgrounds, try "Use readable text color" and see why a tag is hidden in tooltips or the broker.
- **Private Notes** - Cancel edits or undo a deletion before saving.
- **Note Cleanup Wizard** - Check how many notes will change before cleanup or a restore.
- **Export / Import Settings** - See what an import will replace or keep before you confirm.
- **Global Sync** - Where character friends are available, review which lists a removal affects. Turning off "Enable Global Friend Sync" under Data & AddOns > Global Sync stops pending changes.
- **Streamer Mode** - Turning off "Show Streamer Mode Button" under Privacy > Streamer Mode keeps your privacy settings. "Show your character" can still display your character name and realm on stream.
- **Friend Local Time** - Enable "Show Friend Local Time" under Friendlist > Display Options, then right-click a friend and choose "Set Local Time". Pick a city for automatic daylight saving changes, enter a fixed UTC offset or paste a shared time.
- **Ignore List** - Confirm who to unblock. If you use both Global Ignore List and EnhanceQoL, the globe opens a choice of lists.
- **Who** - See how many saved searches you'll lose before turning off search history.
- **Guild** - Find members by their displayed nicknames.
- **Auto Raid Assist** - Browse all saved players and distinguish characters with similar names.
- **Raid Tools** - Promotions now show success only after the rank changes. "Balance DPS" pauses without a damage meter and remembers your choice.
- **Performance** - BetterFriendlist skips unnecessary list updates and loads windows, tools and skins as needed. These appear separately in WoW's AddOns list.
- **AddOns** - If part of BetterFriendlist fails to load, chat shows the reason when WoW provides one.

#### Fixed

- **Blocking friends** - A block is canceled if the selected Battle.net friend changes or disappears before confirmation.
- **Startup** - Damaged group, filter, raid shortcut or theme settings could prevent startup. After a group repair, "Sync Groups to Friend Note" stays off until you enable it again.
- **AddOn compatibility** - Missing features in CustomNames, LibSharedMedia or LibDataBroker could prevent BetterFriendlist from opening.
- **Friends** - A friend in several groups could stay highlighted after you selected someone else.
- **Guild** - Two members could appear selected after the roster changed order.
- **Guild** - Confirming a guild invitation now checks again that you're out of combat and still have permission to invite.
- **Auto Raid Assist** - Players whose names loaded late could miss promotions inside raid instances. Promotions still wait until combat ends.
- **Streamer Mode** - The Note Cleanup Wizard, note backups and Auto Raid Assist could expose Real ID names or full BattleTags in lists and searches.
- **QuickFilters** - Filters could still match private notes or BattleTags while Streamer Mode or Blizzard’s name masking was active.

### WoW Retail & WoW Forever

#### Added

- **Invitable** - Filter for online friends you can invite, including those with several characters online on one Battle.net account.
- **Column font** - Right-click a table header and choose "Column font" to change the font, size, effects or color of that column's text.
- **Fit width to content** - Double-click a column edge or use the header's right-click menu. Enable "Automatic column width" under Friendlist > Table to keep the width fitted as rows change.
- **Show Column Label** - Hide individual labels under Friendlist > Table or by right-clicking a header. You can still sort, move and resize the columns.

#### Improved

- **Table** - The header menu separates "This column" from "Entire table". Resetting all widths and automatic sizing asks for confirmation.
- **Friend Requests** - In Modern and Table, open pending requests from the BetterFriendlist menu even with the tab hidden.
- **Recent Allies and Recruit a Friend** - Clear a search directly from the empty list when nothing matches.
- **Quick Join** - See when combat prevents you from requesting an invite.
- **Ruleset** - Groups, searches and filters now recognize WoW Forever Hardcore.

#### Compatibility

- **Ruleset** - Retail 12.2 and WoW Forever 1.60.2 can show a friend's ruleset separately from their zone in the friends list, Table, tooltips and broker.
- **Party invites** - On Retail 12.2 and WoW Forever 1.60.2, you can invite a compatible character even if another character on the same account has an incompatible ruleset.
- **Name masking** - BetterFriendlist follows WoW's privacy settings for your BattleTag and your friends' BattleTags and Real ID names. Searching for a hidden name or BattleTag no longer reveals the matching friend.

#### Fixed

- **Table** - Name sorting uses the short BattleTag when WoW restricts sorting by Real ID name.
- **Table** - Game icons and reasons for unavailable invites could disappear during Battle.net updates.
- **Friend Requests** - If WoW can't open the confirmation for a Title Friend or BattleTag request, it stays unsent.

### WoW Forever

#### Improved

- **Streamer Mode** - With "Force BattleTag" selected under Privacy > Streamer Mode, Title Friends show the account name you originally added, even when offline.

#### Fixed

- **Friends** - Right-clicking a friend in combat could show an “Interface action failed” message even when the menu opened normally.

### WoW Retail

#### Added

- **Similar names** - In 12.2, searches with no direct matches can suggest names even if you mistype a letter or swap two adjacent letters. Turn off "Similar names" in the filter menu to hide suggestions.
- **Recent Allies** - In 12.2, right-click an eligible online ally to send a BattleTag friend request. WoW asks for confirmation first.

#### Improved

- **Copy Links** - In 12.2, copy fields for links, BattleTags, character names and shared times are read-only.

#### Fixed

- **Friend Tooltip** - Hovering over a friend playing WoW Forever now shows the localized Skyborne race name instead of a placeholder.

#### Compatibility

- **Battle.net** - WoW 12.2 removes broadcasts. BetterFriendlist hides the broadcast editor and omits the broadcast section from the classic friend tooltip.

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
