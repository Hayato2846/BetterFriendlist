local _, namespace = ...
local BFL = namespace.BFL

function BFL.InstallGuildBrokerTooltip(GuildBroker, viewState, sources)
	local LQT = BFL.QTip
	local AddNameToEditBox, AddTooltipSeparator, ApplyBrokerFontToFontString, ApplyBrokerFontToTooltip,
		ApplyBrokerFooterSeparatorStyle, ApplyElvUISkin, C, ClassColorTextByFile, CompareMembers,
		FormatGuildBrokerDisplay, FormatLastOnline, GetClassIcon, GetGuildMOTDLabel, GetGuildNickname,
		GetStatusIcon, L, MAX_TOOLTIP_HEIGHT, MOTD_MAX_WIDTH, ReleaseDetailTooltip, RemoveElvUISkin,
		SORT_COMPARATORS, SafeGetGuildInfo, SafeGetGuildMOTD, SafeIsInGuild, guildBrokerTooltipEventGate,
		tooltipKey = sources()

	local function FilterMembers(members, filter, excludeSelf, samplePlayerFullName)
		if filter == "all" and not excludeSelf then
			return members
		end

		local playerFullName = samplePlayerFullName
		if excludeSelf and not playerFullName then
			local playerName = UnitName("player")
			local playerRealm = GetNormalizedRealmName()
			playerFullName = playerName and playerRealm and (playerName .. "-" .. playerRealm) or nil
		end

		local filtered = {}
		for _, member in ipairs(members) do
			local include = true
			if excludeSelf and playerFullName and member.fullName == playerFullName then
				include = false
			end
			if include and filter == "online" then
				if not member.online then
					include = false
				end
			end
			if include then
				table.insert(filtered, member)
			end
		end
		return filtered
	end

	local function GroupMembers(members, mode)
		if mode == "none" or not mode then
			return nil, members
		end

		local groups = {}
		local groupOrder = {}
		local groupOrderSet = {}

		for _, member in ipairs(members) do
			local key
			if mode == "by_rank" then
				key = member.rank or "Unknown"
			elseif mode == "by_class" then
				key = member.className or "Unknown"
			end

			if not groups[key] then
				groups[key] = {}
				if not groupOrderSet[key] then
					table.insert(groupOrder, key)
					groupOrderSet[key] = true
				end
			end
			table.insert(groups[key], member)
		end

		-- Sort group order: by rankIndex for rank mode, alphabetical for class mode
		if mode == "by_rank" then
			table.sort(groupOrder, function(a, b)
				local memberA = groups[a] and groups[a][1]
				local memberB = groups[b] and groups[b][1]
				if memberA and memberB then
					return (memberA.rankIndex or 99) < (memberB.rankIndex or 99)
				end
				return a < b
			end)
		else
			table.sort(groupOrder)
		end

		return { groups = groups, order = groupOrder }
	end

	local function GetColoredLevelText(level)
		if not level or level == 0 then
			return C("gray", "??")
		end

		return BFL.BrokerUtils.ColorLevelByDifficulty(level)
	end

	local function OnMemberLineClick(cell, data, mouseButton)
		if not data or not data.online then
			return
		end

		local actualButton = mouseButton or GetMouseButtonClicked()
		local hasUsableFullName = data.fullName and data.fullName ~= "Unknown"

		if IsAltKeyDown() then
			-- Invite to group
			if hasUsableFullName then
				BFL.InviteUnit(data.fullName)
			end
		elseif IsShiftKeyDown() then
			-- Copy name to chat
			if data.name and data.name ~= "Unknown" then
				AddNameToEditBox(data.name, data.realm)
			end
		elseif actualButton == "RightButton" then
			-- Context menu
			GuildBroker:OpenMemberContextMenu(data)
		elseif actualButton == "LeftButton" and hasUsableFullName and not InCombatLockdown() then
			local friendMenu = BFL:GetModule("NativeFriendMenu")
			if friendMenu then friendMenu:ShowWhisperUnavailable() end
		end
	end

	local rosterReleaseTimer
	local function TooltipCleanup(tt)
		BFL.BrokerUtils.ClearActiveBrokerTooltip(tt)
		ReleaseDetailTooltip()
		if viewState.tooltip == tt then
			viewState.tooltip = nil
			guildBrokerTooltipEventGate.active = false
			-- A refresh hides the old tooltip before showing its replacement.
			if not rosterReleaseTimer then
				local timer = C_Timer.NewTimer(0, function()
					rosterReleaseTimer = nil
					if not guildBrokerTooltipEventGate.active then GuildBroker:InvalidateCache() end
				end)
				rosterReleaseTimer = timer
			end
		end
		BFL.BrokerUtils.ScheduleBrokerTooltipRelease(LQT, tt)

		-- Remove ElvUI skin artifacts so released tooltips are clean
		RemoveElvUISkin(tt)

		BFL.BrokerUtils.RestoreBrokerTooltipLayout(tt)
	end

	local function SetupTooltipAutoHide(tt, anchorFrame)
		BFL.BrokerUtils.SetupTooltipAutoHide(tt, anchorFrame, LQT, function()
			return viewState.detailTooltip
		end)
	end

	local function GetFooterHeight(settings)
		settings = settings or BetterFriendlistDB
		local showHints = settings and settings.guildBrokerShowHints ~= false
		local height = 55 -- base: separator + total line + filter line + padding
		if showHints then
			height = height + 95 -- 6 hint lines (6*14) + 2 separators (2*5) + spacing = 94, +1 padding
		end
		return height
	end

	local function FormatGuildBrokerClickHint()
		return C("ltblue", L("GUILD_BROKER_HINT_LEFT_CLICK")) .. L("GUILD_BROKER_HINT_TOGGLE")
	end

	local function RenderFixedFooter(footerFrame, sample, settings)
		settings = settings or BetterFriendlistDB
		-- Clear existing children (both own .lines and cross-module .content)
		if footerFrame.lines then
			for _, line in ipairs(footerFrame.lines) do
				line:Hide()
			end
		end
		if footerFrame.content then
			for _, region in ipairs(footerFrame.content) do
				region:Hide()
			end
		end
		footerFrame.lines = footerFrame.lines or {}
		local index = 0

		local function NextRegion(create)
			index = index + 1
			local region = footerFrame.lines[index]
			if not region then
				region = create()
				footerFrame.lines[index] = region
			end
			region:Show()
			return region
		end

		local function AddLine(text, fontObject)
			fontObject = fontObject or "GameTooltipText"
			local fs = NextRegion(function()
				return footerFrame:CreateFontString(nil, "OVERLAY", fontObject)
			end)
			ApplyBrokerFontToFontString(fs, fontObject == "GameTooltipTextSmall" and -2 or 0, settings)
			fs:SetText(text)
			return fs
		end

		local function AddSeparator()
			local line = NextRegion(function()
				return footerFrame:CreateTexture(nil, "OVERLAY")
			end)
			ApplyBrokerFooterSeparatorStyle(line, settings)
			return line
		end

		local yOffset = -5

		-- Separator
		local sep1 = AddSeparator()
		sep1:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
		sep1:SetPoint("TOPRIGHT", footerFrame, "TOPRIGHT", -10, yOffset)
		yOffset = yOffset - 8

		-- Total line
		local onlineCount, totalCount = GuildBroker:GetGuildCounts(sample and sample.members)
		if settings and settings.guildBrokerExcludeSelf then
			totalCount = math.max(0, totalCount - 1)
			onlineCount = math.max(0, onlineCount - 1)
		end
		local totalText = string.format(L("GUILD_BROKER_TOTAL_COUNT"), onlineCount, totalCount)
		local totalLine = AddLine(L("GUILD_BROKER_TOOLTIP_HEADER") .. ": " .. C("green", totalText), "GameTooltipText")
		totalLine:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
		totalLine:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
		yOffset = yOffset - 18

		-- Filter line
		local currentFilter = settings and settings.guildBrokerFilter or "online"
		local filterText
		if currentFilter == "all" then
			filterText = L("GUILD_BROKER_FILTER_ALL")
		else
			filterText = L("GUILD_BROKER_FILTER_ONLINE")
		end
		local filterLine = AddLine(L("GUILD_BROKER_FILTER_LABEL") .. C("ltyellow", filterText), "GameTooltipText")
		filterLine:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
		filterLine:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
		yOffset = yOffset - 18

		-- Hints
		local showHints = settings and settings.guildBrokerShowHints ~= false
		if showHints then
			local sep2 = AddSeparator()
			sep2:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			sep2:SetPoint("TOPRIGHT", footerFrame, "TOPRIGHT", -10, yOffset)
			yOffset = yOffset - 5

			local hint1 = AddLine(C("ltgray", L("GUILD_BROKER_HINT_MEMBER_ACTIONS")), "GameTooltipTextSmall")
			hint1:SetPoint("TOP", footerFrame, "TOP", 0, yOffset)
			yOffset = yOffset - 14

			local hint2 = AddLine(
				C("ltblue", L("GUILD_BROKER_HINT_CLICK_WHISPER"))
					.. L("GUILD_BROKER_HINT_WHISPER")
					.. "  "
					.. C("ltblue", L("GUILD_BROKER_HINT_RIGHT_CLICK_MENU"))
					.. L("GUILD_BROKER_HINT_CONTEXT_MENU"),
				"GameTooltipTextSmall"
			)
			hint2:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			hint2:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
			yOffset = yOffset - 14

			local hint3 = AddLine(
				C("ltblue", L("GUILD_BROKER_HINT_ALT_CLICK"))
					.. L("GUILD_BROKER_HINT_INVITE")
					.. "  "
					.. C("ltblue", L("GUILD_BROKER_HINT_SHIFT_CLICK"))
					.. L("GUILD_BROKER_HINT_COPY"),
				"GameTooltipTextSmall"
			)
			hint3:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			hint3:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
			yOffset = yOffset - 14

			local sep3 = AddSeparator()
			sep3:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			sep3:SetPoint("TOPRIGHT", footerFrame, "TOPRIGHT", -10, yOffset)
			yOffset = yOffset - 5

			local hint4 = AddLine(C("ltgray", L("GUILD_BROKER_HINT_ICON_ACTIONS")), "GameTooltipTextSmall")
			hint4:SetPoint("TOP", footerFrame, "TOP", 0, yOffset)
			yOffset = yOffset - 14

			local hint5 = AddLine(
				FormatGuildBrokerClickHint(),
				"GameTooltipTextSmall"
			)
			hint5:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			hint5:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
			yOffset = yOffset - 14

			local hint6 = AddLine(
				C("ltblue", L("GUILD_BROKER_HINT_RIGHT_CLICK"))
					.. L("GUILD_BROKER_HINT_SETTINGS")
					.. "  "
					.. C("ltblue", L("GUILD_BROKER_HINT_MIDDLE_CLICK"))
					.. L("GUILD_BROKER_HINT_CYCLE_FILTER"),
				"GameTooltipTextSmall"
			)
			hint6:SetPoint("TOPLEFT", footerFrame, "TOPLEFT", 10, yOffset)
			hint6:SetPoint("RIGHT", footerFrame, "RIGHT", -10, yOffset)
		end
	end

	local function CreateDetailTooltip(cell, data)
		if not data then
			return
		end

		ReleaseDetailTooltip()

		-- Bail out if main tooltip is gone
		if not viewState.tooltip or not viewState.tooltip:IsShown() then
			return
		end

		local tt2 = BFL.BrokerUtils.GetOrCreateBrokerDetailTooltip("BetterFriendlistGuildBrokerDetailTooltip")
		tt2:ClearLines()
		BFL.BrokerUtils.AnchorBrokerDetailTooltip(tt2, cell, viewState.tooltip)

		-- Header
		tt2:SetText(ClassColorTextByFile(data.classFile, data.name or "Unknown"))

		-- Rank
		if data.rank and data.rank ~= "" then
			tt2:AddDoubleLine(C("ltblue", L("GUILD_BROKER_COL_RANK")), data.rank)
		end

		-- Level
		if data.level and data.level > 0 then
			tt2:AddDoubleLine(C("ltblue", L("GUILD_BROKER_COL_LEVEL")), GetColoredLevelText(data.level))
		end

		-- Class
		if data.className and data.className ~= "" then
			tt2:AddDoubleLine(
				C("ltblue", L("GUILD_BROKER_COL_CLASS")),
				ClassColorTextByFile(data.classFile, data.className)
			)
		end

		-- Zone
		if data.zone and data.zone ~= "" then
			tt2:AddDoubleLine(C("ltblue", L("GUILD_BROKER_COL_ZONE")), data.zone)
		end

		-- Status
		if data.online then
			if data.isAFK then
				tt2:AddDoubleLine(C("ltblue", L("STATUS_LABEL")), C("gold", AWAY or "Away"))
			elseif data.isDND then
				tt2:AddDoubleLine(C("ltblue", L("STATUS_LABEL")), C("gold", DND or "DND"))
			end
		else
			local lastOnline = FormatLastOnline(
				data.lastOnlineYears, data.lastOnlineMonths, data.lastOnlineDays, data.lastOnlineHours
			)
			if lastOnline and lastOnline ~= "" then
				tt2:AddDoubleLine(C("ltblue", L("GUILD_BROKER_COL_LAST_ONLINE")), C("gray", lastOnline))
			end
		end

		-- Professions
		if data.professions and data.professions ~= "" then
			tt2:AddLine(" ")
			tt2:AddDoubleLine(C("ltblue", L("GUILD_BROKER_COL_PROFESSIONS")), data.professions)
		end

		-- Note
		if data.note and data.note ~= "" then
			tt2:AddLine(" ")
			tt2:AddLine(C("ltblue", L("GUILD_BROKER_COL_NOTE")))
			tt2:AddLine(data.note, 1, 1, 1, true)
		end

		-- Officer Note
		local canViewOfficer = false
		if C_GuildInfo and C_GuildInfo.CanViewOfficerNote then
			local okOfficerView, result = pcall(C_GuildInfo.CanViewOfficerNote)
			canViewOfficer = okOfficerView and result or false
		end
		if canViewOfficer and data.officerNote and data.officerNote ~= "" then
			tt2:AddLine(" ")
			tt2:AddLine(C("ltblue", L("GUILD_BROKER_COL_OFFICER_NOTE")))
			tt2:AddLine(C("ltyellow", data.officerNote), 1, 1, 1, true)
		end

		local known = BFL:GetModule("KnownCharacters")
		if known then known:AddGuildTooltipLines(tt2, data.fullName) end
		tt2:Show()
		viewState.detailTooltip = tt2
	end

	local function CreateLibQTipTooltip(anchorFrame, sample)
		local settings = sample and sample.settings or BetterFriendlistDB
		local comparison = sample and sample.comparison
		if not LQT then
			return nil
		end

		-- Dismiss any other BFL broker tooltip (prevents overlap when hovering between plugins)
		if not sample then
			BFL.BrokerUtils.DismissActiveBrokerTooltip()
		end

		-- Define columns
		local columns = {
			{ key = "Nickname",    label = L("GUILD_BROKER_COL_NICKNAME"),     align = "LEFT",   setting = "guildBrokerShowColNickname",    default = false },
			{ key = "Name",        label = L("GUILD_BROKER_COL_NAME"),         align = "LEFT",   setting = "guildBrokerShowColName",        default = true },
			{ key = "Level",       label = L("GUILD_BROKER_COL_LEVEL"),        align = "CENTER", setting = "guildBrokerShowColLevel",       default = true },
			{ key = "Class",       label = L("GUILD_BROKER_COL_CLASS"),        align = "LEFT",   setting = "guildBrokerShowColClass",       default = true },
			{ key = "Professions", label = L("GUILD_BROKER_COL_PROFESSIONS"),  align = "LEFT",   setting = "guildBrokerShowColProfessions", default = false },
			{ key = "Rank",        label = L("GUILD_BROKER_COL_RANK"),         align = "LEFT",   setting = "guildBrokerShowColRank",        default = true },
			{ key = "Zone",        label = L("GUILD_BROKER_COL_ZONE"),         align = "LEFT",   setting = "guildBrokerShowColZone",        default = true },
			{ key = "Note",        label = L("GUILD_BROKER_COL_NOTE"),         align = "LEFT",   setting = "guildBrokerShowColNote",        default = false },
			{ key = "OfficerNote", label = L("GUILD_BROKER_COL_OFFICER_NOTE"), align = "LEFT",   setting = "guildBrokerShowColOfficerNote", default = false },
			{ key = "LastOnline",  label = L("GUILD_BROKER_COL_LAST_ONLINE"),  align = "CENTER", setting = "guildBrokerShowColLastOnline",  default = true },
		}

		-- Build active columns based on settings and column order
		local columnOrder = settings and settings.guildBrokerColumnOrder
		local activeColumns = {}
		local orderedColumns = {}

		local function IsColumnVisible(col)
			if comparison and not comparison.columns[col.key] then return false end
			local visible = settings and settings[col.setting]
			if visible == nil then
				visible = col.default
			end
			return visible ~= false
		end

		if columnOrder and #columnOrder > 0 then
			for _, colKey in ipairs(columnOrder) do
				for _, c in ipairs(columns) do
					if c.key == colKey then
						table.insert(orderedColumns, c)
						break
					end
				end
			end

			for _, col in ipairs(columns) do
				local found = false
				for _, ordered in ipairs(orderedColumns) do
					if ordered.key == col.key then
						found = true
						break
					end
				end
				if not found then
					table.insert(orderedColumns, col)
				end
			end
		else
			orderedColumns = columns
		end

		for _, col in ipairs(orderedColumns) do
			if IsColumnVisible(col) then
				table.insert(activeColumns, col)
			end
		end

		-- Officer Note visibility gated by permission
		local canViewOfficer = sample ~= nil
		if not sample and C_GuildInfo and C_GuildInfo.CanViewOfficerNote then
			local okOfficerView, result = pcall(C_GuildInfo.CanViewOfficerNote)
			canViewOfficer = okOfficerView and result or false
		end
		if not canViewOfficer then
			local filtered = {}
			for _, col in ipairs(activeColumns) do
				if col.key ~= "OfficerNote" then
					table.insert(filtered, col)
				end
			end
			activeColumns = filtered
		end

		if #activeColumns == 0 then
			table.insert(activeColumns, columns[1])
		end

		local numColumns = #activeColumns
		local alignArgs = {}
		for _, col in ipairs(activeColumns) do
			table.insert(alignArgs, col.align)
		end

		local function AddGuildMOTDRow(tt)
			local motd = sample and (sample.motd or "") or SafeGetGuildMOTD()
			if motd == "" then
				return false
			end

			local motdRow = tt:AddRow()
			local motdCell = motdRow:GetCell(1)
			motdCell:SetColSpan(numColumns)
			motdCell:SetJustifyH("LEFT")
			if motdCell.SetMaxWidth then
				pcall(motdCell.SetMaxWidth, motdCell, MOTD_MAX_WIDTH)
			end
			if motdCell.FontString then
				if motdCell.FontString.SetWordWrap then
					pcall(motdCell.FontString.SetWordWrap, motdCell.FontString, true)
				end
				if motdCell.FontString.SetNonSpaceWrap then
					pcall(motdCell.FontString.SetNonSpaceWrap, motdCell.FontString, true)
				end
			end

			local motdLabel = GetGuildMOTDLabel()
			motdCell:SetText(C("ltyellow", motdLabel) .. " " .. C("white", motd))
			return true
		end

		local tt = sample
			and BFL.BrokerUtils.AcquireSettingsTooltip(anchorFrame, (sample.tooltipKey or "BetterFriendlistSettingsGuildBrokerSample"), sample, numColumns, alignArgs)
			or LQT:AcquireTooltip(tooltipKey, numColumns, unpack(alignArgs))
		if not tt then
			return nil
		end

		if not sample then BFL.BrokerUtils.BindBrokerTooltipCleanup(tt, TooltipCleanup) end

		local sampleSummary
		local status, err = xpcall(function()
			tt:Clear()
			if not sample then
				tt:SmartAnchorTo(anchorFrame)
				tt.anchorFrame = anchorFrame
				SetupTooltipAutoHide(tt, anchorFrame)
				tt:SetFrameStrata("HIGH")
			end

			-- ElvUI Skin: Apply ElvUI template (hides NineSlice, applies ElvUI backdrop)
			ApplyElvUISkin(tt)

			-- No guild: show a simple, clean tooltip without footer/scroll infrastructure
			if not sample and not SafeIsInGuild() then
				-- Hide leftover footer and reset scroll anchors from a previous in-guild tooltip (pooled frame reuse)
				if tt.footerFrame then
					tt.footerFrame:Hide()
				end
				if tt.ScrollFrame then
					tt.ScrollFrame:ClearAllPoints()
					tt.ScrollFrame:SetPoint("TOPLEFT", tt, "TOPLEFT", 10, -10)
					tt.ScrollFrame:SetPoint("BOTTOMRIGHT", tt, "BOTTOMRIGHT", -10, 10)
				end

				local headerRow = tt:AddHeadingRow()
				local headerCell = headerRow:GetCell(1)
				headerCell:SetColSpan(numColumns)
				headerCell:SetFontObject(BetterFriendlistFontNormalLarge or "GameTooltipHeaderText")
				headerCell:SetJustifyH("LEFT")
				headerCell:SetText(C("dkyellow", L("GUILD_BROKER_TITLE")))
				AddTooltipSeparator(tt)

				local noGuildRow = tt:AddRow()
				local noGuildCell = noGuildRow:GetCell(1)
				noGuildCell:SetColSpan(numColumns)
				noGuildCell:SetJustifyH("CENTER")
				noGuildCell:SetText(C("gray", L("GUILD_BROKER_NO_GUILD")))

				-- Show icon action hints if enabled
				local showHints = settings and settings.guildBrokerShowHints ~= false
				if showHints then
					AddTooltipSeparator(tt)
					local hint1 = tt:AddRow()
					local hint1Cell = hint1:GetCell(1)
					hint1Cell:SetColSpan(numColumns)
					hint1Cell:SetJustifyH("CENTER")
					hint1Cell:SetText(C("ltblue", L("GUILD_BROKER_HINT_LEFT_CLICK")) .. L("GUILD_BROKER_HINT_TOGGLE"))

					local hint2 = tt:AddRow()
					local hint2Cell = hint2:GetCell(1)
					hint2Cell:SetColSpan(numColumns)
					hint2Cell:SetJustifyH("CENTER")
					hint2Cell:SetText(
						C("ltblue", L("GUILD_BROKER_HINT_RIGHT_CLICK")) .. L("GUILD_BROKER_HINT_SETTINGS")
						.. "  " .. C("ltblue", L("GUILD_BROKER_HINT_MIDDLE_CLICK")) .. L("GUILD_BROKER_HINT_CYCLE_FILTER")
					)
				end

				ApplyBrokerFontToTooltip(tt, nil, settings)
				tt:UpdateLayout()
				tt:Show()
				return
			end

			-- Fixed Footer Frame (only when in a guild)
			if not tt.footerFrame then
				tt.footerFrame = CreateFrame("Frame", nil, tt)
				tt.footerFrame:SetPoint("BOTTOMLEFT", tt, "BOTTOMLEFT", 0, 0)
				tt.footerFrame:SetPoint("BOTTOMRIGHT", tt, "BOTTOMRIGHT", 0, 0)
			end
			local footerHeight = comparison and 0 or GetFooterHeight(settings)
			tt.footerFrame:SetHeight(math.max(1, footerHeight))
			tt.footerFrame:SetShown(footerHeight > 0)

			if tt.ScrollFrame then
				tt.ScrollFrame:ClearAllPoints()
				tt.ScrollFrame:SetPoint("TOP", tt, "TOP", 0, -10)
				tt.ScrollFrame:SetPoint("LEFT", tt, "LEFT", 10, 0)
				tt.ScrollFrame:SetPoint("RIGHT", tt, "RIGHT", -10, 0)
				tt.ScrollFrame:SetPoint("BOTTOM", footerHeight > 0 and tt.footerFrame or tt,
					footerHeight > 0 and "TOP" or "BOTTOM", 0, 0)
			end

			if footerHeight > 0 then RenderFixedFooter(tt.footerFrame, sample, settings) end
			tt:SetMaxHeight(MAX_TOOLTIP_HEIGHT)
			tt:UpdateLayout()

			-- Header
			local headerRow = tt:AddHeadingRow()
			local headerCell = headerRow:GetCell(1)
			headerCell:SetColSpan(numColumns)
			BFL.BrokerUtils.SizeSettingsComparisonCell(headerCell, comparison, numColumns, true)
			headerCell:SetFontObject(BetterFriendlistFontNormalLarge or "GameTooltipHeaderText")
			headerCell:SetJustifyH("LEFT")

			local guildName = sample and sample.guildName or SafeGetGuildInfo() or L("GUILD_BROKER_NO_GUILD")
			headerCell:SetText(C("dkyellow", guildName))
			AddGuildMOTDRow(tt)
			AddTooltipSeparator(tt)

			if comparison and comparison.hints then
				if settings.guildBrokerShowHints ~= false then
					BFL.BrokerUtils.AddSettingsComparisonRow(tt, comparison, { FormatGuildBrokerClickHint() })
				end
				ApplyBrokerFontToTooltip(tt, nil, settings)
				tt:UpdateLayout()
				tt:Show()
				return
			end

			-- Column Headers
			local headerCells = {}
			for _, col in ipairs(activeColumns) do
				table.insert(headerCells, C("ltyellow", col.label))
			end
			BFL.BrokerUtils.AddSettingsComparisonRow(tt, comparison, headerCells)
			AddTooltipSeparator(tt)

			-- Collect and process roster data
			local members
			if sample then
				members = {}
				local roster = BFL:GetModule("GuildRosterData")
				local maxRows = roster:ResolveRosterRowLimit(settings.guildBrokerMaxRows or 100, #sample.members)
				for index = 1, maxRows do
					members[index] = sample.members[index]
				end
			else
				members = GuildBroker:CollectGuildRoster()
			end

			-- Apply filter (with self-exclusion)
			local currentFilter = not sample and viewState.previewData and "all"
				or (settings and settings.guildBrokerFilter or "online")
			local excludeSelf = settings and settings.guildBrokerExcludeSelf
			members = FilterMembers(members, currentFilter, excludeSelf, sample and sample.playerFullName)
			local matchingRows = #members

			-- Apply sort
			local sortMode = settings and settings.guildBrokerSortMode or "name"
			local comparator = SORT_COMPARATORS[sortMode] or CompareMembers
			table.sort(members, comparator)

			-- Apply grouping
			local groupMode = (not comparison or comparison.groups) and settings and settings.guildBrokerGroupMode or "none"
			local groupData, flatMembers = GroupMembers(members, groupMode)

			local displayedCount = 0
			local rowIconSize = BFL.BrokerUtils.GetBrokerRowIconSize(settings)

			-- Helper: render a single member row
			local function RenderMemberRow(member, indent)
				indent = indent or ""
				local cellValues = {}

				local hideLevelAtMax = settings and settings.guildBrokerHideLevelAtMax
				local maxLevel = BFL.GetMaxLevel and BFL.GetMaxLevel() or 80
				local showClassIcons = settings and settings.guildBrokerShowClassIcons
				local customNickColor = settings and settings.guildBrokerNicknameColor
				local customRankColor = settings and settings.guildBrokerRankColor
				local customZoneColor = settings and settings.guildBrokerZoneColor
				local customNoteColor = settings and settings.guildBrokerNoteColor
				local customOfficerNoteColor = settings and settings.guildBrokerOfficerNoteColor

				for _, col in ipairs(activeColumns) do
					local val = ""
					if col.key == "Nickname" then
						local nick = GetGuildNickname(member)
						if nick ~= "" then
							if member.online then
								if customNickColor then
									local hex = string.format("%02x%02x%02x",
										math.floor(customNickColor[1] * 255),
										math.floor(customNickColor[2] * 255),
										math.floor(customNickColor[3] * 255))
									val = C(hex, nick)
								else
									val = ClassColorTextByFile(member.classFile, nick)
								end
							else
								val = C("gray", nick)
							end
						end
					elseif col.key == "Name" then
						local classIcon = showClassIcons and GetClassIcon(member.classFile, rowIconSize) or ""
						if classIcon ~= "" then
							classIcon = classIcon .. " "
						end
						local statusIcon = ""
						if member.online and (member.isAFK or member.isDND) then
							statusIcon = GetStatusIcon(member.isAFK, member.isDND, member.isMobile) .. " "
						end
						local nameText = ClassColorTextByFile(member.classFile, member.name or "Unknown")
						if not member.online then
							nameText = C("gray", member.name or "Unknown")
						end
						val = indent .. classIcon .. statusIcon .. nameText
					elseif col.key == "Level" then
						if hideLevelAtMax and member.level and member.level >= maxLevel then
							val = ""
						elseif member.online then
							val = GetColoredLevelText(member.level)
						else
							val = C("gray", tostring(member.level or ""))
						end
					elseif col.key == "Class" then
						if member.online then
							val = ClassColorTextByFile(member.classFile, member.className or "")
						else
							val = C("gray", member.className or "")
						end
					elseif col.key == "Professions" then
						val = member.professions or ""
					elseif col.key == "Rank" then
						local rankText = member.rank or ""
						if not member.online then
							val = C("gray", rankText)
						elseif customRankColor and rankText ~= "" then
							local hex = string.format("%02x%02x%02x",
								math.floor(customRankColor[1] * 255),
								math.floor(customRankColor[2] * 255),
								math.floor(customRankColor[3] * 255))
							val = C(hex, rankText)
						else
							val = rankText
						end
					elseif col.key == "Zone" then
						local zoneText = member.online and (member.zone or "") or ""
						if zoneText ~= "" and member.online and customZoneColor then
							local hex = string.format("%02x%02x%02x",
								math.floor(customZoneColor[1] * 255),
								math.floor(customZoneColor[2] * 255),
								math.floor(customZoneColor[3] * 255))
							val = C(hex, zoneText)
						else
							val = zoneText
						end
					elseif col.key == "Note" then
						local noteText = member.note or ""
						if noteText ~= "" and customNoteColor then
							local hex = string.format("%02x%02x%02x",
								math.floor(customNoteColor[1] * 255),
								math.floor(customNoteColor[2] * 255),
								math.floor(customNoteColor[3] * 255))
							val = C(hex, noteText)
						else
							val = noteText
						end
					elseif col.key == "OfficerNote" then
						local offNoteText = member.officerNote or ""
						if offNoteText ~= "" and customOfficerNoteColor then
							local hex = string.format("%02x%02x%02x",
								math.floor(customOfficerNoteColor[1] * 255),
								math.floor(customOfficerNoteColor[2] * 255),
								math.floor(customOfficerNoteColor[3] * 255))
							val = C(hex, offNoteText)
						else
							val = offNoteText
						end
					elseif col.key == "LastOnline" then
						if member.online then
							val = C("green", L("GUILD_BROKER_LAST_ONLINE_NOW"))
						else
							val = C("gray", FormatLastOnline(
								member.lastOnlineYears, member.lastOnlineMonths,
								member.lastOnlineDays, member.lastOnlineHours
							))
						end
					end
					table.insert(cellValues, val)
				end

				local row = BFL.BrokerUtils.AddSettingsComparisonRow(tt, comparison, cellValues)
				row:SetColor(0, 0, 0, 0)
				displayedCount = displayedCount + 1
				if sample then return end

				-- Hover highlight + detail tooltip
				row:SetScript("OnEnter", function()
					row:SetColor(0.2, 0.4, 0.6, 0.3)
					CreateDetailTooltip(row, member)
				end)
				row:SetScript("OnLeave", function()
					row:SetColor(0, 0, 0, 0)
					ReleaseDetailTooltip()
				end)

				-- Click handler
				row:SetScript("OnMouseUp", function(frame, button)
					if viewState.previewData then
						return
					end
					OnMemberLineClick(nil, member, button)
				end)

				local friendMenu = not viewState.previewData and BFL:GetModule("NativeFriendMenu")
				if friendMenu and member.online and not BFL:IsSecret(member.fullName)
					and type(member.fullName) == "string" and member.fullName ~= "Unknown"
				then
					friendMenu:UpdateBrokerRow(row, {
						type = "wow",
						name = member.fullName:gsub(" ", ""),
						connected = true,
						_isMock = member._isMock,
					}, true)
				end

			end

			-- Render content: grouped or flat
			local rowBudget = comparison and comparison.rowBudget or sample and sample.rowBudget or math.huge
			if groupData then
				local collapsedGroups = not sample and settings and settings.guildBrokerCollapsedGroups or {}
				local displayedRankGroupCount = 0
				local groupBudget = math.floor(rowBudget / math.max(1, #groupData.order))
				if comparison then groupBudget = math.max(1, groupBudget) end

				for _, groupKey in ipairs(groupData.order) do
					local groupMembers = groupData.groups[groupKey]
					if groupMembers and #groupMembers > 0 then
						local collapsed = collapsedGroups[groupKey]
						if groupMode == "by_rank" then
							if displayedRankGroupCount > 0 then
								AddTooltipSeparator(tt)
							end
							displayedRankGroupCount = displayedRankGroupCount + 1
						end

						-- Group header row
						local groupRow = tt:AddRow()
						local groupCell = groupRow:GetCell(1)
						groupCell:SetColSpan(numColumns)
						BFL.BrokerUtils.SizeSettingsComparisonCell(groupCell, comparison, numColumns, true)
						groupCell:SetJustifyH("LEFT")

						local prefix = collapsed and "+ " or "- "
						local countText = string.format("(%d)", #groupMembers)

						-- Color by class file for class grouping
						local headerText
						if groupMode == "by_class" then
							local sampleMember = groupMembers[1]
							headerText = ClassColorTextByFile(sampleMember.classFile, prefix .. groupKey) .. " " .. C("gray", countText)
						elseif groupMode == "by_rank" then
							local rankColor = settings and settings.guildBrokerRankColor
							if rankColor then
								local hex = string.format("%02x%02x%02x",
									math.floor(rankColor[1] * 255),
									math.floor(rankColor[2] * 255),
									math.floor(rankColor[3] * 255))
								headerText = C(hex, prefix .. groupKey) .. " " .. C("gray", countText)
							else
								headerText = C("gold", prefix .. groupKey) .. " " .. C("gray", countText)
							end
						else
							headerText = C("gold", prefix .. groupKey) .. " " .. C("gray", countText)
						end
						groupCell:SetText("  " .. headerText)

						if not sample then
							-- Group header hover
							groupRow:SetScript("OnEnter", function()
								groupRow:SetColor(0.2, 0.2, 0.2, 0.5)
								ReleaseDetailTooltip()
							end)
							groupRow:SetScript("OnLeave", function()
								groupRow:SetColor(0, 0, 0, 0)
							end)

							-- Toggle collapse on click
							groupRow:SetScript("OnMouseUp", function()
								if viewState.previewData then
									return
								end
								if not settings.guildBrokerCollapsedGroups then
									settings.guildBrokerCollapsedGroups = {}
								end
								if settings.guildBrokerCollapsedGroups[groupKey] then
									settings.guildBrokerCollapsedGroups[groupKey] = nil
								else
									settings.guildBrokerCollapsedGroups[groupKey] = true
								end
								GuildBroker:RefreshTooltip()
							end)

						end

						-- Render members (if not collapsed)
						if not collapsed then
							for index = 1, math.min(#groupMembers, groupBudget) do
								RenderMemberRow(groupMembers[index], "    ")
								if comparison and displayedCount >= rowBudget then break end
							end
						end
						if comparison and displayedCount >= rowBudget then break end
					end
				end
			else
				-- Flat list
				for index = 1, math.min(#flatMembers, rowBudget) do
					RenderMemberRow(flatMembers[index])
				end
			end
			if sample and (not comparison or comparison.summary) then
				local eligibleRows = #FilterMembers(sample.members, currentFilter, excludeSelf, sample.playerFullName)
				sampleSummary = string.format(L("SETTINGS_LEGACY_SAMPLE_GUILD_ROWS"), matchingRows, eligibleRows, displayedCount)
			end

			-- Empty state
			if displayedCount == 0 then
				AddTooltipSeparator(tt)
				local emptyRow = tt:AddRow()
				local emptyCell = emptyRow:GetCell(1)
				emptyCell:SetColSpan(numColumns)
				BFL.BrokerUtils.SizeSettingsComparisonCell(emptyCell, comparison, numColumns, true)
				emptyCell:SetJustifyH("CENTER")
				emptyCell:SetText(C("gray", L("GUILD_BROKER_NO_MEMBERS_ONLINE")))
			end

			ApplyBrokerFontToTooltip(tt, nil, settings)

			local maxContentHeight = MAX_TOOLTIP_HEIGHT - footerHeight
			tt:SetMaxHeight(maxContentHeight)
			tt:UpdateLayout()

			tt:SetHeight(tt:GetHeight() + footerHeight)

			-- Fix Slider Anchor (must stop at footer)
			if tt.Slider and tt.Slider:IsShown() then
				tt.Slider:ClearAllPoints()
				tt.Slider:SetPoint("TOPRIGHT", tt, "TOPRIGHT", -10, -10)
				tt.Slider:SetPoint("BOTTOMRIGHT", tt.footerFrame, "TOPRIGHT", -10, 0)

				if tt.ScrollFrame then
					tt.ScrollFrame:SetPoint("RIGHT", tt, "RIGHT", -30, 0)
				end
			end

			tt:Show()
		end, geterrorhandler())

		if not status then
			tt:Clear()
			local errRow = tt:AddRow()
			local errCell = errRow:GetCell(1)
			errCell:SetText("Error rendering guild tooltip")
			local errRow2 = tt:AddRow()
			local errCell2 = errRow2:GetCell(1)
			errCell2:SetText(tostring(err))
			tt:Show()
			if not sample then
				SetupTooltipAutoHide(tt, anchorFrame)
			end
		end

		if not sample then
			if rosterReleaseTimer then
				rosterReleaseTimer:Cancel()
				rosterReleaseTimer = nil
			end
			BFL.BrokerUtils.SetActiveBrokerTooltip(tt, LQT, function() return viewState.detailTooltip end)
			guildBrokerTooltipEventGate.active = true
		end

		return tt, status and sampleSummary
	end

	function GuildBroker:RenderTooltipSample(parent, sample)
		local tt, summary = CreateLibQTipTooltip(parent, sample)
		local onlineCount, totalCount = self:GetGuildCounts(sample.members)
		local applicants = BetterFriendlistDB.guildBrokerShowApplicants ~= false and 2 or 0
		local label, icon = FormatGuildBrokerDisplay(sample.guildName, onlineCount, totalCount, applicants)
		return tt, label, icon, summary
	end

	return CreateLibQTipTooltip
end
