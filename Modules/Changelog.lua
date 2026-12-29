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

-- Generated from CHANGELOG.md by the explicit changelog sync.
local RELEASE_VERSIONS = {
	"3.3.0-beta2",
	"3.3.0-beta1",
	"3.2.9",
	"3.2.8",
	"3.2.7",
	"3.2.6",
	"3.2.5",
	"3.2.4",
	"3.2.3",
	"3.2.2",
	"3.2.1",
	"3.2.0",
}

local releaseHeaders, installedVersion
local function GetReleaseHeaders()
	if releaseHeaders and installedVersion == BFL.VERSION then return releaseHeaders end
	installedVersion = BFL.VERSION
	releaseHeaders = {}
	for index, version in ipairs(RELEASE_VERSIONS) do
		if version == "DRAFT" or version == "Unreleased" then version = installedVersion or version end
		releaseHeaders[index] = { version = version }
	end
	return releaseHeaders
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
	local dialogs = BFL:GetInteractionModule("Dialogs")
	if dialogs then return dialogs:ShowCopy(url, title, 350) end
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
	if not self.ReadReleaseNotes then BFL:LoadOnDemandAddOn(BFL.OPTIONS_ADDON) end
	return self.ReadReleaseNotes and self:ReadReleaseNotes() or {}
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
	entries = entries or GetReleaseHeaders()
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
	local entries = GetReleaseHeaders()
	if not self:GetUnreadVersions(entries)[version] then return end
	local state = GetReadState(entries)
	state.versions[version] = true
	BFL:GetModule("DB"):Set("changelogReadState", state)
end

function Changelog:ResetReadState()
	local previous = GetReleaseHeaders()[2]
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
