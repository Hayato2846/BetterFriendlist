local repo = assert(arg[1], "repository root required")
local file = assert(io.open(repo .. "/Modules/GuildFrame.lua", "rb"))
local source = file:read("*a")
file:close()
local checks = 0
local function Check(condition, message)
	checks = checks + 1
	assert(condition, message)
end

local function Text()
	return { value = "old text", SetText = function(self, value) self.value = value end }
end

for _, mainline in ipairs({ true, false }) do
	local member = { name = "Ada", fullName = "Ada-Realm", guildIndex = 1, guid = "Player-1", online = true }
	local snapshot, clubSnapshot, newsSnapshot = {}, {}, {}
	local roster = { rosterSnapshotCache = snapshot, clubMemberSnapshotCache = clubSnapshot, guildNewsCache = newsSnapshot }
	local collected = 0
	function roster:IsInGuild() return true end
	function roster:HasClubMemberInfoAPI() return mainline end
	function roster:CollectRoster(options)
		Check(options.includeClubInfo == mainline, "render and lookup keep the client-specific roster enrichment")
		collected = collected + 1
		return { member }, { total = 1, online = 1 }
	end
	local BFL = { HasModernScrollBox = mainline, Modules = { GuildRosterData = roster } }
	function BFL:RegisterModule(name, module) self.Modules[name] = module; return module end
	function BFL:GetModule(name) return self.Modules[name] end
	function BFL:IsGuildTabEnabled() return true end
	local env = setmetatable({ ScrollBoxConstants = {} }, { __index = _G })
	env._G = env
	local setProvider = assert(load(source .. "\nreturn function(provider) viewState.dataProvider = provider end", "GuildFrame", "t", env))(
		"BetterFriendlist", BFL)
	assert(loadfile(repo .. "/BetterFriendlist_DirectoryViews/GuildWindow.lua", "t", env))(
		"BetterFriendlist_DirectoryViews", { BFL = BFL })
	local guild = BFL:GetModule("GuildFrame")
	assert(loadfile(repo .. "/BetterFriendlist_DirectoryViews/GuildFrameRenderer.lua", "t", env))(
		"BetterFriendlist_DirectoryViews", BFL)
	local renderMember = guild.UpdateMemberButton
	guild.ApplyColumnWidths = function() end
	local visible = true
	local frame = { IsShown = function() return visible end }
	env.BetterFriendsFrame = { GuildFrame = frame, IsShown = frame.IsShown }
	guild.frame = frame
	guild.PassesFilter = function() return true end
	guild.SortMembers = function() end
	guild:BuildDisplayList()
	guild.guildNewsEntries = { {} }
	local newsRow = { entry = {}, displayText = "news", text = Text() }
	frame.FeatureBar = { newsRows = { newsRow } }
	local panel = { _currentMember = member, Hide = function(self) self.hidden = true end }
	guild._infoPanel = panel
	guild.UpdateHeaderInfo, guild.UpdateGuildFeatureBar = function() end, function() end
	guild.UpdateEmptyState, guild.UpdateFilterHighlight = function() end, function() end

	local row = { memberData = member, nameText = Text(), rankText = Text(), Show = function() end, Hide = function() end }
	local entry = { member = member, index = 1 }
	local provider = { entries = { entry } }
	function provider:GetSize() return #self.entries end
	function provider:Enumerate() return ipairs(self.entries) end
	function provider:Flush() self.entries = {} end
	function provider:InsertTable(values)
		for _, data in ipairs(values) do self.entries[#self.entries + 1] = data end
	end
	if mainline then
		local scrollBox = { offset = 15 }
		function scrollBox:GetDataProvider() return provider end
		function scrollBox:GetDerivedScrollOffset() return self.offset end
		function scrollBox:ForEachFrame(callback) callback(row, entry) end
		function scrollBox:ScrollToOffset(offset, immediate)
			Check(offset == 15 and immediate, "reopen restores the scroll position after filling the provider")
			self.restored = true
		end
		frame.ScrollBox = scrollBox
		setProvider(provider)
		guild._retailRowData = { entry }
	else
		guild.classicButtons = { row }
		frame.FauxScroll = { GetHeight = function() return 100 end }
		env.FauxScrollFrame_Update = function() end
		env.FauxScrollFrame_GetOffset = function() return 0 end
	end
	guild.UpdateMemberButton = function(_, button, data) button.memberData = data end
	guild:OnMemberClick(row, "LeftButton")
	Check(guild.selectedMember.fullName == member.fullName and guild.selectedMember ~= member,
		"selection retains a compact identity")
	local bar = {
		SetColorTexture = function() end,
		Show = function(self) self.shown = true end,
		Hide = function(self) self.shown = false end,
	}
	local recycled = { selectionBar = bar, bg = { SetColorTexture = function() end } }
	local function highlighted(name, index, guid)
		renderMember(guild, recycled, { fullName = name, guildIndex = index, guid = guid, online = true }, index)
		return bar.shown
	end
	Check(highlighted("Ada-Realm", 2, "Player-1"), "the selected player follows a roster reorder")
	Check(not highlighted("Grace-Realm", 1, "Player-2"), "the old roster slot is no longer selected")
	Check(not highlighted("Ada-Realm", 1, "Player-2"), "a different GUID overrides a matching name")
	Check(highlighted("Ada-Realm", 3, ""), "missing GUID falls back to the full name")
	Check(not highlighted("Ada-Other", 1, nil), "same first name on another realm is not selected")
	guild:OnMemberClick({ memberData = { fullName = "Unknown", guildIndex = 1, guid = "" } }, "LeftButton")
	Check(not highlighted("Unknown", 1, nil), "placeholder names cannot select multiple pending rows")
	guild:OnMemberClick(row, "LeftButton")
	visible = false
	env.BFL_GuildFrame_OnHide(frame)
	Check(not guild.guildMembers and #guild:GetDisplayList() == 0 and not guild._retailRowData,
		"hiding releases the view roster, display list and row data")
	Check(not row.memberData and row.nameText.value == "" and row.rankText.value == "", "pooled rows release their member data")
	Check(not guild.guildNewsEntries and not newsRow.entry and newsRow.text.value == "", "news widgets release their view data")
	Check(panel.hidden and not panel._currentMember, "the member panel releases its selected record")
	if mainline then Check(provider:GetSize() == 0 and not entry.member, "the Retail provider and old elements release member data") end
	Check(guild:GetMemberByName("Ada") == member and not guild.guildMembers,
		"an explicit hidden lookup works without repopulating the view")
	local beforeReopen = collected
	guild:OnGuildRosterUpdate()
	Check(not guild.guildMembers and collected == beforeReopen, "hidden roster events do not rebuild the view")
	Check(roster.rosterSnapshotCache == snapshot and roster.clubMemberSnapshotCache == clubSnapshot and roster.guildNewsCache == newsSnapshot,
		"the shared background caches remain intact")
	visible = true
	guild:Refresh()
	Check(collected == beforeReopen + 1 and #guild:GetDisplayList() == 1, "reopening rebuilds the visible list once")
	if mainline then
		Check(provider:GetSize() == 1 and provider.entries[1].member == member and frame.ScrollBox.restored,
			"the original provider is reused and its scroll position restored")
	else
		Check(row.memberData == member, "the Classic row is reused with current member data")
	end
end
io.write(("[OK] Guild view release: %d checks\n"):format(checks))
