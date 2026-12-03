-- Modules/Changelog.lua
-- Displays the changelog in a scrollable window

local ADDON_NAME, BFL = ...
local L = BFL.L
local Changelog = BFL:RegisterModule("Changelog", {})

local FONT_FLAGS = "SLUG"

local function ApplyChangelogFont(fontString)
	if not fontString or not BFL.FontManager then
		return
	end
	local font, size, flags = fontString:GetFont()
	if flags ~= BFL.FontManager:GetFontFlags(FONT_FLAGS) then
		BFL.FontManager:SafeSetFont(fontString, font, size, FONT_FLAGS)
	end
end

local function CreateChangelogText(parent, template)
	local fontString = parent:CreateFontString(nil, "OVERLAY", template)
	ApplyChangelogFont(fontString)
	return fontString
end

-- The Settings Center creates fresh text when an entry is expanded.
function Changelog:ApplyContentFonts(frame)
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:IsObjectType("FontString") then
			ApplyChangelogFont(region)
		end
	end
	for _, child in ipairs({ frame:GetChildren() }) do
		self:ApplyContentFonts(child)
	end
end

local SUPPORT_LINKS = {
	{ id = "discord", key = "DiscordButton", labelKey = "CHANGELOG_DISCORD",
		popupKey = "CHANGELOG_POPUP_DISCORD", url = "https://discord.gg/dpaV8vh3w3" },
	{ id = "github", key = "GitHubButton", labelKey = "CHANGELOG_GITHUB",
		popupKey = "CHANGELOG_POPUP_GITHUB", url = "https://github.com/Hayato2846/BetterFriendlist/issues" },
	{ id = "kofi", key = "KoFiButton", labelKey = "CHANGELOG_SUPPORT",
		popupKey = "CHANGELOG_POPUP_SUPPORT", url = "https://ko-fi.com/hayato2846" },
}
local function GetAccentColor(fallbackR, fallbackG, fallbackB, fallbackA)
	if BFL.GetThemeAccentColor then
		return BFL:GetThemeAccentColor(fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1)
	end
	return fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1
end

local function GetSecondaryAccentColor()
	local accentR, accentG, accentB, accentA = GetAccentColor(1, 0.82, 0, 1)
	local tint = 0.32
	return accentR + (1 - accentR) * tint,
		accentG + (1 - accentG) * tint,
		accentB + (1 - accentB) * tint,
		accentA
end

local function FormatSecondaryHeading(content)
	local r, g, b = GetSecondaryAccentColor()
	return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), content)
end

-- Changelog content
local CHANGELOG_TEXT = [[# Changelog

All notable changes to BetterFriendlist will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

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

## [3.1.9]        - 2026-11-24

Add a third sort criterion, customize friend colors, or move Settings independently of the friends list. This update also reduces background work while the friends list is closed.

### All WoW Versions

#### Added
- **Tertiary Sort** - Use Enable Tertiary Sort under Groups & Filters to add a third criterion to the friends list and detailed broker tooltip. The third slot offers the unused options from Secondary Sort, so you can sort by Ruleset, then Faction, then Nickname in WoW Forever.
- **Settings Window** - Use the anchor button in the title bar to detach Settings from the friends list. Drag the title bar to move the window, and its position is saved between sessions. Press Escape to close the detached window.
- **Friend Formatting** - Set or reset individual field colors when Name Formatting or Friend Info Formatting uses Custom. Parentheses and brackets around a single field take on its custom color.
- **Friend Status** - Use `%statusonline%` in a custom info line to show AFK and DND only. The existing `%status%` field also shows Online for available friends.
- **Friend Local Time** - Turn on Show Friend Local Time in Display Options to set a friend's time difference from their right-click menu and see their local time in the tooltip. The option starts off and keeps saved time differences when disabled.

#### Improved
- **Name and Info Formatting** - Each custom format field appears when you select its own Custom preset. Switching presets keeps your saved format.
- **Group Management** - The third sort criterion, In-Game group mode, and Recently Added duration settings appear under their respective options when enabled. Their saved values are kept when you turn an option off.
- **Recently Added** - When the friends list is closed, incoming friend changes are processed together. Changes received in combat can catch up when combat ends.
- **Settings Title Bar** - Blizzard and EllesmereUI use compact title-bar icons for the anchor and preview controls. EllesmereUI gives both controls the same size, and hovering brightens the icon.
- **Beta Features** - Experimental settings pages appear in the sidebar and search when Beta Features is enabled.

#### Fixed
- **Friends List** - Closing the window during a refresh stops work on the unfinished list. The next open refreshes the list again.
- **Group Note Sync** - Pending group and note changes sync when the friends list is open and you're out of combat. Updates for an individual Battle.net friend check that friend's note directly.
- **Drag and Drop** - Drag friends between groups with single-click whispering enabled. The drag preview uses the name shown in the friends list and matches the current theme.
- **Raid Tab** - Group changes and combat transitions no longer update the raid controls while the Raid tab or friends window is closed. Auto Raid Assist continues to work in the background.
- **Guild News** - News updates wait until the Guild News panel is visible.
- **Who** - The search countdown updates only while its buttons are visible and picks up at the correct time when reopened.
- **Friends Broker** - The label and tooltip show the same count when a QuickFilter or tag filter is active.
- **Dynamic Tag Groups** - Collapse All Groups and Expand All Groups now apply to tag groups and are available from their right-click menus.
- **Guild Broker** - Online guild members' levels use difficulty colors relative to your character's level.
- **Forever Friend Locations** - When the friends list or broker gets a Forever friend's zone from their Battle.net status, it no longer mistakes text after a dash for the friend's realm.
- **Settings Window** - Controls stay aligned when reading New badges, changing checkboxes, or resizing the window.
- **Friend Tags** - Tag icons keep their editor colors in older right-click menus. The tag hint also accounts for the active dynamic tag group filter.
- **Friend Tag Editor** - Fixed a Lua error when opening certain older tags with custom icons.
- **Custom Theme** - Friend Tag Editor action icons and the welcome message use the configured theme colors.
- **Nickname Hint** - The extra nickname hint stays hidden when the friend's name already shows their nickname.

### WoW Retail & WoW Forever

#### Fixed
- **Social Window** - Opening BetterFriendlist from Blizzard's Social controls respects your window preference and works during combat.
- **Friends Search** - EllesmereUI's Blizzard window skin no longer covers the BetterFriendlist search field with a second background or border.
- **Recent Allies** - Closing the friends window stops a pending search from rebuilding the hidden list.
- **Modern Group Headers** - Korean, Chinese, and Cyrillic group names use fonts that support their characters.
- **Battle.net Friend Tooltips** - Under Other Game Accounts, the Blizzard marker reflects whether a character is on a different realm or belongs to the other faction.
- **Quick Filters** - Removed In Queue and Available for Queue because WoW can block these filters. Existing selections switch back to All Friends.
- **Quick Join** - Group listing changes refresh when you reopen the friends list, reducing background work while it is closed.

### WoW Forever

#### Fixed
- **Escape** - Escape closes BetterFriendlist alongside Blizzard windows when Respect UI Hierarchy is enabled. In combat, Escape also closes the friends list when WoW allows the window to be hidden.
- **Gray Out Other Rulesets** - The setting also dims Retail friends and applies the same gray color to nicknames in custom names and the broker.
- **Title Friend Notes** - BetterFriendlist does less work in the background while your friends list is closed or you're in combat.

---

## [3.1.8]        - 2026-11-23

### All WoW Versions

#### Added
- **Nickname Sorting** - Sort by nickname first or use it to break ties in the friends list and detailed broker tooltip.
- **Broker Friend Tags** - The detailed tooltip can show a Tags column and the same tag groups as your friends list. Use the filter menu to pick or search for tags. Right-click a friend to manage their tags or a tag group to edit it.
- **Dynamic Tag Groups** - You can limit tag groups to online friends playing your version of WoW or using only the Battle.net app. Your other friends keep their tags and still appear in the friends list.

#### Fixed
- **Nicknames** - Editing a nickname stays with the friend you picked, even if two friends have the same display name. Changes made in CustomNames show up in the friends list and broker tooltip, including for BattleTags with no linked characters.
- **Drag and Drop** - Letting go over a friend row no longer moves the friend you were dragging.
- **Friends List** - Fixed cases where a list update could make you whisper, invite, favorite, or remove the wrong friend.

### WoW Retail & WoW Forever

#### Fixed
- **CustomNames** - The CustomNames option shows up in the right-click menu for Battle.net friends when Menu Bridge is enabled.

### WoW Forever

#### Added
- **Gray Out Other Rulesets** - Dim online friends playing on a different Forever ruleset in the friends list and detailed broker tooltip.
- **Ruleset Sorting** - Sort by Forever ruleset first or use it to break ties in the friends list and detailed broker tooltip.

#### Fixed
- **Title Friend Groups** - Fixed a bug that could leave you stuck with the "link isn't ready" message when trying to put a Title Friend in a group.
- **Title Friend Notes** - You can edit short notes you already had on Title Friends without reloading.

---

## [3.1.7]        - 2026-11-22

### All WoW Versions

#### Improved
- **Ruleset Search** - Find Forever friends by ruleset using names such as RP, Roleplay, RP-PvP, or Roleplay PvP. Searching for PvP also finds friends on RP-PvP.
- **Quick Filters** - WoW Forever Only is now called Forever Only.

#### Fixed
- **Forever Ruleset Display** - Battle.net friends show Normal, PvP, RP, or RP-PvP when their game status identifies the ruleset, including when realm information is unavailable. The ruleset also appears for additional game accounts. Unfamiliar ruleset labels are shown as supplied by Battle.net.

### WoW Forever

#### Added
- **My Ruleset Only** - This quick filter shows online friends playing on your own Forever ruleset.

---

## [3.1.6]        - 2026-11-21

### WoW Retail & WoW Forever

#### Fixed
- **Battle.net Party Invites** - The invite button works when WoW provides realm information without a numeric realm ID.

---

## [3.1.5]        - 2026-11-21

### All WoW Versions

#### Fixed
- **Remove Friend** - Character friends can be removed from the right-click menu using Blizzard's confirmation dialog.
- **Friend Notes** - Editing a character friend's note no longer shows an erroneous player-not-found message.
- **Friends List** - Newly added character friends and accepted friend requests appear sooner once the game delivers their details.

### WoW Retail & WoW Forever

#### Fixed
- **Modern Raid Tab** - Online raid and party members have class-colored row backgrounds again.

---

## [3.1.4]        - 2026-11-17

### All WoW Versions

#### Improved
- **Blizzard Friendlist Access** - Moved the option to Advanced under Diagnostics and disabled it once for the 3.1.4 update. Re-enabling requires confirmation that this is for diagnostics only; BetterFriendlist fully replaces Blizzard's friends list and does not support running both lists in parallel.

### WoW Retail & WoW Forever

#### Fixed
- **Who Searches** - A /who command rejected during the search cooldown no longer overwrites the text in the Who search box.

### WoW Forever

#### Improved
- **Who Searches** - Blizzard's wait messages appear in the Who tab in your game client's language. Searches with no result or recognized wait message still show the timeout notice.

### WoW Classic

#### Fixed
- **Who Sorting** - The Name, Level, and Class sort order is kept when Who results refresh or the Who tab is reopened.

---

## [3.1.3]        - 2026-11-15

### All WoW Versions

#### Fixed
- **Settings Menu** - The Settings entry in the contacts menu keeps its normal size when marked New.

---

## [3.1.2]        - 2026-11-14

### All WoW Versions

#### Added
- **Favorite Icon** - Choose the Modern Blizzard favorite star where available, alongside the existing BFL and Blizzard styles.
- **Settings Window** - Everyone now uses the redesigned Settings. Resize the window and keep your preferred size; narrow windows use a separate preview and help window that docks on the free side and remembers its width, height and collapsed state. Open or close it from the Settings edge, use setting tooltips while it is closed, or widen Settings to bring the panel back inside.
- **New Settings** - New options and their categories carry the same New badge as unread changelog entries. Click an individual setting to mark it read; category badges clear when all their new options have been read. Read status is saved per profile.
- **Settings Scrolling** - Enable smooth mouse-wheel scrolling in Settings independently of the friends list. Disabled by default.
- **Window Fonts** - Set fonts and sizes for window titles and main action buttons separately, with previews and a reset to their original fonts.
- **Input Dialogs** - Create groups, tags, and sections, rename groups, or copy links and names in windows that match your BFL theme. You can choose native input dialogs under Theme.
- **BFL Avatar** - Dark, Custom, ElvUI and EllesmereUI hide the avatar by default. Turn off Hide BFL Avatar under Theme to show it again.

#### Improved
- **Side Windows** - Dialogs and hints use the free space beside the friends list and switch sides when needed. In the Modern layout, they prefer the selected tab side.
- **Scrollbars** - Modern scrollbars retain their Blizzard appearance and use the accent color of Dark, Custom, ElvUI or EllesmereUI themes. Disabled scroll arrows stay gray.
- **Friend Tag Editor** - A redesigned editor matches Settings, with tag search, clearer sections, drag-and-drop feedback and direct list actions. Edit icons or custom paths, text, colors and visibility with live previews and pinnable help; per-tag drafts are kept until you apply or discard them, including when switching tags or resizing.
- **Name Formatting** - Browse format fields in a list under Setting details, collapsed by default. Click a field to select its token for copying.
- **QuickFilters & Sorters** - Manage filters and sorters in a simpler list, with descriptions for built-in filters and clearer game and status icons. Matching Blizzard icons are used where available; the remaining icons will be updated in a future release.
- **Groups** - Create a group from a group header, Group Management, or Group Order.

#### Fixed
- **Display Changes** - Button text and group counters refresh after switching display modes or changing UI scale.
- **Themes** - Raid Roster Help and the Assist All checkbox use the selected theme throughout, and button hover effects no longer reveal their original artwork. Footer backgrounds no longer extend into the friends list or leave an extra panel beside Add New Friend.
- **Known Characters** - The tooltip no longer repeats the character already shown above. Other known characters remain available, including when a friend is offline.
- **Tag Sections** - Hiding or showing a section updates its tags and dynamic tag groups immediately. Each tag keeps its previous visibility choices.
- **Settings Performance** - Reduced pauses when changing pages, toggling QuickFilters or changing Simple Mode with the Dark or Custom theme.
- **Theme Settings** - Selecting Dark or Custom immediately shows its customization controls. Broker tooltip appearance options are shown only for themes that support them.
- **Settings Controls** - Disabled controls, including EllesmereUI dropdowns, look inactive throughout Settings; their rows still offer hover explanations.
- **Recently Added Group** - Duration Value accepts only numbers.
- **Settings Preview** - Empty-group notices identify the groups actually hidden in the preview.
- **Dynamic Tag Groups** - Friends in a tag group leave No Group, including when it has been renamed. Group invitation counts and actions use the members shown in that group.
- **Group Names** - Create and Rename accept letters after a popup slot was used for numeric input.
- **Friend Invites** - Right-click menus preserve Blizzard's invitation action and offer a character picker when multiple accounts are available.
- **Window Position and Scaling** - The friends list restores its saved position after switching display modes or reopening near a screen corner. Settings stays within the available screen space when the friends list scale changes.
- **Raid Tab** - Party members whose names WoW temporarily hides show as Unknown. Raid members appear as soon as WoW provides their name, even if the raid roster is still loading.

### WoW Retail & WoW Forever

#### Added
- **Friend Tabs** - Place Modern tabs on the left or right of the friends list, with the right side as the default. The window keeps the selected tab rail on screen when you change sides.

#### Improved
- **Quick Join** - Group tooltips show when a listing welcomes new players.

#### Fixed
- **Search Field** - With ElvUI loaded and the Blizzard theme selected, the native search field no longer draws an extra background over BFL's search box.

### WoW Forever

#### Improved
- **Quick Join** - Group tooltips show when a listing uses Discord voice chat.

#### Fixed
- **Title Friends** - Whisper is available for Title Friends who appear offline. WoW looks up the character to whisper.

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

local function NormalizeEntryID(value)
	value = tostring(value or ""):lower():gsub("[^%w]+", "-"):gsub("^-+", ""):gsub("-+$", "")
	if value == "" then
		value = "entry"
	end
	return value
end

local function FormatVersionTitle(version)
	local template = L.CHANGELOG_HEADER_VERSION or "Version %s"
	local ok, title = pcall(string.format, template, tostring(version or ""))
	if ok and title and title ~= "" then
		return title
	end
	return "Version " .. tostring(version or "")
end

local function ConvertBlockToInfoEntry(block)
	if type(block) ~= "table" then
		return nil
	end
	if block.type == "separator" then
		return { type = "spacer", height = 8 }
	end
	local content = block.content or ""
	if content == "" then
		return nil
	end
	if block.type == "h3" then
		return { type = "text", text = "|cffffd100" .. content .. "|r" }
	elseif block.type == "h4" then
		return { type = "text", text = FormatSecondaryHeading(content) }
	elseif block.type == "list_item" then
		return { type = "text", text = "- " .. content }
	end
	return { type = "text", text = content }
end

local function RecalculateHeight(contentFrame, entryFrames)
	local totalHeight = 10
	for _, frame in ipairs(entryFrames) do
		totalHeight = totalHeight + frame:GetHeight() + 5
	end
	contentFrame:SetHeight(totalHeight)
end

local function ShowCopyDialog(url, title)
	return BFL:GetModule("Dialogs"):ShowCopy(url, title, 350)
end

function Changelog:ShowCopyDialog(url, title)
	ShowCopyDialog(url, title)
end

local function GetChangelogActions()
	local links = {}
	for index, link in ipairs(SUPPORT_LINKS) do
		links[index] = {
			id = link.id,
			key = link.key,
			icon = link.id,
			url = link.url,
			label = L[link.labelKey],
			popup = L[link.popupKey],
		}
	end
	return links
end

function Changelog:GetSupportLinks()
	local links = {}
	for index, link in ipairs(SUPPORT_LINKS) do
		links[index] = {
			id = link.id,
			url = link.url,
			label = L[link.popupKey],
			shortLabel = (L[link.labelKey]:gsub("^%s+", "")),
		}
	end
	return links
end

function Changelog:GetEntries()
	-- Both views show the same draft/release list. Drafts retain their badge and
	-- use the installed version rather than hiding behind a literal DRAFT title.
	return ParseChangelog(CHANGELOG_TEXT, BFL.VERSION)
end

function Changelog:GetSettingsCenterEntries(limit)
	local entries = {}
	for index, entryData in ipairs(self:GetEntries()) do
		if limit and #entries >= limit then
			break
		end
		local content = {}
		for _, block in ipairs(entryData.blocks or {}) do
			local infoEntry = ConvertBlockToInfoEntry(block)
			if infoEntry then
				content[#content + 1] = infoEntry
			end
		end
		if #content == 0 then
			content[#content + 1] = {
				type = "text",
				text = L.SETTINGS_CENTER_CHANGELOG_EMPTY or "No release notes available.",
			}
		end
		entries[#entries + 1] = {
			type = "expandable",
			id = "bfl-changelog-" .. NormalizeEntryID(entryData.version or index),
			title = FormatVersionTitle(entryData.version),
			rightText = entryData.date,
			bflChangelogVersion = entryData.version,
			entries = content,
		}
	end
	return entries
end

function Changelog:ShowDiscordPopup()
	ShowCopyDialog("https://discord.gg/dpaV8vh3w3", L.CHANGELOG_POPUP_DISCORD)
end

local function GetReadState(entries)
	local DB = BFL:GetModule("DB")
	local state = DB:Get("changelogReadState")
	if type(state) == "table" and type(state.through) == "string" and state.through ~= "" and type(state.versions) == "table" then
		return state
	end
	local through = DB:Get("lastChangelogVersion", "0.0.0")
	if through == "0.0.0" and entries[2] then
		through = entries[2].version
	end
	state = { through = through, versions = {} }
	DB:Set("changelogReadState", state)
	return state
end

local function IsNewerVersion(version, through)
	if version == through then return false end
	local versionParts = { version:match("^v?(%d+)%.(%d+)%.(%d+)(.*)$") }
	local throughParts = { through:match("^v?(%d+)%.(%d+)%.(%d+)(.*)$") }
	if #versionParts == 0 or #throughParts == 0 then return true end
	for index = 1, 3 do
		local current, read = tonumber(versionParts[index]), tonumber(throughParts[index])
		if current ~= read then return current > read end
	end
	return throughParts[4] ~= ""
end

function Changelog:GetUnreadVersions(entries)
	entries = entries or self:GetEntries()
	local state = GetReadState(entries)
	local unread = {}
	local throughIndex
	for index, entry in ipairs(entries) do
		if entry.version == state.through then
			throughIndex = index
			break
		end
	end
	for index, entry in ipairs(entries) do
		local version = entry.version
		local newer = throughIndex and index < throughIndex
		if not throughIndex then newer = IsNewerVersion(version, state.through) end
		if newer and not state.versions[version] then
			unread[version] = true
		end
	end
	return unread
end

function Changelog:HasUnreadVersions()
	return next(self:GetUnreadVersions()) ~= nil
end

function Changelog:MarkVersionRead(version)
	local entries = self:GetEntries()
	if not self:GetUnreadVersions(entries)[version] then return end
	local state = GetReadState(entries)
	state.versions[version] = true
	BFL:GetModule("DB"):Set("changelogReadState", state)
end

function Changelog:ResetReadState()
	local previous = self:GetEntries()[2]
	BFL:GetModule("DB"):Set("changelogReadState", { through = previous and previous.version or "0.0.0", versions = {} })
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.home then self:RefreshReleaseBadges(review.home.entries) end
end

function Changelog:GetNewBadge()
	-- Text-only compatibility for retired Settings Center integrations.
	return NEW_CAPS or L.SETTINGS_CENTER_NEW
end

function Changelog:Initialize()
	self:GetUnreadVersions()
	-- Setup PortraitButton for Classic - create entirely in Lua for full control
	if BFL.IsClassic and BetterFriendsFrame then
		self:SetupClassicPortraitButton()
	end
end

function Changelog:SetupClassicPortraitButton()
	local frame = BetterFriendsFrame
	if not frame then
		return
	end

	-- Hide the default portrait from ButtonFrameTemplate
	if frame.portrait then
		frame.portrait:Hide()
	end

	-- Keep the portrait on a separate surface for the Classic layout and skins.
	local button = CreateFrame("Button", "BFL_ClassicPortraitButton", frame)
	button:EnableMouse(false)
	button:SetSize(60, 60)

	-- Ensure it sits above the frame background
	button:SetFrameLevel(frame:GetFrameLevel() + 5)

	-- Portrait Icon
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Textures\\PortraitIcon")
	icon:SetSize(60, 60)
	icon:SetPoint("CENTER")
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	button.Icon = icon

	-- Apply circular mask to the icon
	local mask = button:CreateMaskTexture()
	mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetSize(60, 60)
	mask:SetPoint("CENTER")
	icon:AddMaskTexture(mask)

	-- Position relative to main frame
	button:ClearAllPoints()
	button:SetPoint("TOPLEFT", -5, 7)

	-- Store reference
	frame.PortraitButton = button
	frame.PortraitIcon = icon
end

local function CreateSupportButton(frame, parent, link, modern)
	local template = modern and "SharedButtonTemplate" or "UIPanelButtonTemplate"
	local button = CreateFrame("Button", nil, parent, template)
	button.BFL_DarkManagedSubtree = true
	button:SetText(link.label)
	local label = button:GetFontString()
	ApplyChangelogFont(label)
	if label then
		label:ClearAllPoints()
		label:SetPoint("LEFT", 25, 0)
		label:SetPoint("RIGHT", -7, 0)
		label:SetJustifyH("CENTER")
	end
	if modern then
		for _, event in ipairs({ "OnShow", "OnEnter", "OnLeave", "OnEnable", "OnDisable" }) do
			button:HookScript(event, function(owner)
				ApplyChangelogFont(owner:GetFontString())
			end)
		end
	end

	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetSize(14, 14)
	icon:SetPoint("LEFT", 10, 0)
	button.BFL_SupportIcon = icon
	table.insert(frame.BFL_AccentTextures, icon)

	local mask = button:CreateMaskTexture()
	mask:SetSize(14, 14)
	mask:SetPoint("LEFT", 10, 0)
	mask:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\" .. link.icon .. ".blp")
	icon:AddMaskTexture(mask)

	button:SetScript("OnClick", function()
		ShowCopyDialog(link.url, link.popup)
	end)
	return button
end

function Changelog:CreateSupportButtons(surface, parent, modern)
	local buttons = {}
	for index, link in ipairs(GetChangelogActions()) do
		buttons[index] = CreateSupportButton(surface, parent, link, modern)
	end
	self:ApplySurfaceAccent(surface)
	return buttons
end

function Changelog:RefreshAccentColors()
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.home and review.home.entries then
		self:ApplySurfaceAccent(review.home)
		self:RefreshReleaseBadges(review.home.entries)
	end
	if review and review.support then self:ApplySurfaceAccent(review.support) end
end

function Changelog:ApplySurfaceAccent(frame)
	local accentR, accentG, accentB = GetAccentColor(1, 0.82, 0, 1)
	local secondaryAccentR, secondaryAccentG, secondaryAccentB = GetSecondaryAccentColor()
	if frame.BFL_AccentTextures then
		for _, texture in ipairs(frame.BFL_AccentTextures) do
			if texture and texture.SetColorTexture then
				texture:SetColorTexture(accentR, accentG, accentB, 1)
			elseif texture and texture.SetVertexColor then
				texture:SetVertexColor(accentR, accentG, accentB, 1)
			end
		end
	end
	if frame.BFL_AccentFontStrings then
		for _, fontString in ipairs(frame.BFL_AccentFontStrings) do
			if fontString and fontString.SetTextColor then
				fontString:SetTextColor(accentR, accentG, accentB)
			end
		end
	end
	if frame.BFL_SecondaryAccentFontStrings then
		for _, fontString in ipairs(frame.BFL_SecondaryAccentFontStrings) do
			if fontString and fontString.SetTextColor then
				fontString:SetTextColor(secondaryAccentR, secondaryAccentG, secondaryAccentB)
			end
		end
	end
end

function Changelog:RefreshReleaseBadges(entryFrames)
	local unread = self:GetUnreadVersions()
	for _, entry in ipairs(entryFrames) do
		entry:RefreshHeader(unread[entry.Version] == true)
	end
end

local RELEASE_HEADER_HEIGHT = 24

local function CreateReleaseHeader(parent, entryData, modern)
	local template = modern and "BFLModernGroupHeaderTemplate" or "BetterFriendsGroupHeaderTemplate"
	local header = CreateFrame("Button", nil, parent, template)
	header.BFL_SettingsReleaseHeader = true
	header.BFL_DarkManagedSubtree = true
	header:SetHeight(RELEASE_HEADER_HEIGHT)
	header:SetPoint("TOPLEFT")
	header:SetPoint("TOPRIGHT")

	local title = header.HeaderText or header:GetFontString()
	ApplyChangelogFont(title)
	title:ClearAllPoints()
	title:SetPoint("LEFT", 25, 0)
	title:SetJustifyH("LEFT")
	title:SetWordWrap(false)
	title:SetText(FormatVersionTitle(entryData.version))

	if header.CountText then header.CountText:Hide() end
	if header.CollapseButton then
		header.CollapseButton:ClearAllPoints()
		header.CollapseButton:SetPoint("LEFT", 6, 0)
		header.CollapseButton:EnableMouse(false)
		title:SetPoint("LEFT", header.CollapseButton, "RIGHT", 4, 0)
		header.elementData = {}
	else
		BFL.SetTextureOrAtlas(header.RightArrow, "friendslist-categorybutton-arrow-left", "Interface\\AddOns\\BetterFriendlist\\Icons\\chevron-right")
		BFL.SetTextureOrAtlas(header.DownArrow, "friendslist-categorybutton-arrow-down", "Interface\\AddOns\\BetterFriendlist\\Icons\\chevron-down")
	end

	local dateLabel = CreateChangelogText(header, "BetterFriendlistFontNormal")
	dateLabel:SetWidth(85)
	dateLabel:SetJustifyH("LEFT")
	dateLabel:SetPoint("RIGHT", -8, 0)
	dateLabel:SetText(entryData.date)

	local badge = BFL:GetModule("NewFeatureBadge"):Create(header)
	badge:SetPoint("RIGHT", dateLabel, "LEFT", -8, 0)
	title:SetPoint("RIGHT", badge, "LEFT", -8, 0)
	header.NewBadge = badge
	return header
end

function Changelog:CreateReleaseEntries(content, frame, onHeightChanged, limit)
	local entries = self:GetEntries()
	local unread = self:GetUnreadVersions(entries)
	local entryFrames = {}
	local reflowEntries = {}
	local previousFrame = nil

	local function UpdateHeight()
		RecalculateHeight(content, entryFrames)
		if onHeightChanged then
			onHeightChanged(content:GetHeight())
		end
	end

	for i, entryData in ipairs(entries) do
		if limit and i > limit then
			break
		end
		local entryFrame = CreateFrame("Frame", nil, content)

		if previousFrame then
			entryFrame:SetPoint("TOPLEFT", previousFrame, "BOTTOMLEFT", 0, -5)
		else
			entryFrame:SetPoint("TOPLEFT", 0, -5)
		end
		entryFrame:SetPoint("RIGHT", content, "RIGHT", -8, 0)

		entryFrame.Version = entryData.version

		-- Content
		local entryContent = CreateFrame("Frame", nil, entryFrame)
		entryContent:SetPoint("TOPLEFT", entryFrame, "TOPLEFT", 0, -RELEASE_HEADER_HEIGHT - 5)
		entryContent:SetPoint("RIGHT", entryFrame)

		local rows = {}
		for _, block in ipairs(entryData.blocks) do
			local region, bullet
			if block.type == "separator" then
				region = entryContent:CreateTexture(nil, "ARTWORK")
				region:SetTexture("Interface\\Common\\UI-TooltipDivider-Transparent")
				region:SetHeight(8)
			else
				local template = "BetterFriendlistFontHighlight"
				if block.type == "h1" then
					template = "BetterFriendlistFontLarge"
				elseif block.type == "h3" or block.type == "h4" then
					template = "BetterFriendlistFontNormal"
				end
				region = CreateChangelogText(entryContent, template)
				region:SetJustifyH("LEFT")
				region:SetText(block.content)
				if block.type == "h3" then
					region:SetTextColor(GetAccentColor(1, 0.82, 0, 1))
					table.insert(frame.BFL_AccentFontStrings, region)
				elseif block.type == "h4" then
					region:SetTextColor(GetSecondaryAccentColor())
					table.insert(frame.BFL_SecondaryAccentFontStrings, region)
				elseif block.type == "list_item" then
					bullet = CreateChangelogText(entryContent, "BetterFriendlistFontHighlight")
					bullet:SetText("•")
				end
			end
			rows[#rows + 1] = { region = region, bullet = bullet, kind = block.type }
		end

		local function LayoutEntry(width)
			local y = -5
			for _, row in ipairs(rows) do
				local left = row.bullet and 30 or 10
				local region = row.region
				region:ClearAllPoints()
				region:SetPoint("TOPLEFT", left, y)
				region:SetWidth(math.max(1, width - left - 10))
				local height = row.kind == "separator" and 8 or region:GetStringHeight()
				if row.bullet then
					row.bullet:ClearAllPoints()
					row.bullet:SetPoint("TOPLEFT", 15, y)
					height = math.max(height, row.bullet:GetStringHeight())
				end
				local gap = row.kind == "h1" and 10 or (row.kind == "separator" and 7 or 5)
				y = y - height - gap
			end
			entryContent:SetHeight(-y)
			entryFrame:SetHeight(RELEASE_HEADER_HEIGHT + 5 - y)
		end

		-- Toggle Logic
		local isExpanded = false

		local function UpdateState()
			if isExpanded then
				LayoutEntry(content:GetWidth() - 8)
				entryContent:Show()
			else
				entryContent:Hide()
				entryFrame:SetHeight(RELEASE_HEADER_HEIGHT)
			end
		end

		local headers = {}
		local function Toggle()
			isExpanded = not isExpanded
			if isExpanded then
				self:MarkVersionRead(entryData.version)
			end
			UpdateState()
			entryFrame:RefreshHeader(false)
			UpdateHeight()
		end

		function entryFrame:RefreshHeader(isUnread)
			local ui = BFL:GetModule("FriendsUI")
			local modern = ui and ui:IsModernActive() == true or false
			local header = headers[modern]
			if not header then
				header = CreateReleaseHeader(self, entryData, modern)
				header:SetScript("OnClick", Toggle)
				headers[modern] = header
			end
			if self.Header and self.Header ~= header then self.Header:Hide() end
			self.Header, self.NewBadge = header, header.NewBadge
			header:Show()
			header.NewBadge:SetShown(isUnread)
			if modern then
				header.elementData.collapsed = not isExpanded
				ui:StyleGroupHeader(header)
			else
				header.RightArrow:SetShown(not isExpanded)
				header.DownArrow:SetShown(isExpanded)
			end
			local style = BFL:GetModule("LegacySettingsStyle")
			if style then style:SkinReleaseHeader(header, modern) end
		end

		reflowEntries[i] = function(width)
			if isExpanded then
				LayoutEntry(width)
			end
		end
		UpdateState()
		entryFrame:RefreshHeader(unread[entryData.version] == true)

		table.insert(entryFrames, entryFrame)
		previousFrame = entryFrame
	end


	local lastWidth
	local function Reflow(_, width)
		if width <= 8 or width == lastWidth then
			return
		end
		lastWidth = width
		for _, reflow in ipairs(reflowEntries) do
			reflow(width - 8)
		end
		UpdateHeight()
	end
	content:HookScript("OnSizeChanged", Reflow)
	UpdateHeight()
	Reflow(content, content:GetWidth())
	return entryFrames
end
