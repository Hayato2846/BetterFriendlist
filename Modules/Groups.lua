-- Modules/Groups.lua
-- Group management module

local ADDON_NAME, BFL = ...
local Groups = BFL:RegisterModule("Groups", {})

-- Built-in groups
local builtinGroups = {
	favorites = {
		id = "favorites",
		name = "Favorites",
		collapsed = false,
		builtin = true,
		order = 1,
		color = { r = 1.0, g = 0.82, b = 0.0 }, -- Gold
		icon = "Interface\\FriendsFrame\\Battlenet-Battleneticon",
	},
	ingame = {
		id = "ingame",
		name = "In-Game",
		collapsed = false,
		builtin = true,
		onlineOnly = true,
		order = 2,
		color = { r = 1.0, g = 0.82, b = 0.0 }, -- Gold
		icon = "Interface\\Icons\\Inv_misc_groupneedmore",
	},
	recentlyadded = {
		id = "recentlyadded",
		name = "Recently Added",
		collapsed = false,
		builtin = true,
		order = 3,
		color = { r = 1.0, g = 0.82, b = 0.0 }, -- Gold (default)
		icon = "Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon",
	},
	nogroup = {
		id = "nogroup",
		name = "No Group",
		collapsed = false,
		builtin = true,
		order = 999,
		color = { r = 0.5, g = 0.5, b = 0.5 }, -- Gray
		icon = "Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon",
	},
}

local rulesetGroupIds, rulesetLabels = {}, {
	PVE = "RULESET_TYPE_NORMAL", PVP = "RULESET_TYPE_PVP", RP = "RULESET_TYPE_RP", RPPVP = "RULESET_TYPE_RPPVP",
	HARDCORE = "RULESET_TYPE_HARDCORE",
}
for index, token in ipairs({ "PVE", "PVP", "RP", "RPPVP", "HARDCORE" }) do
	local id = "ruleset:" .. token
	rulesetGroupIds[token] = id
	builtinGroups[id] = {
		id = id, builtin = true, onlineOnly = true, ruleset = token, order = 899 + index / 10,
		color = { r = 1, g = 0.82, b = 0 },
	}
end

function Groups:GetRulesetGroupId(token)
	return rulesetGroupIds[token]
end

function Groups:GetBuiltinDefaultName(groupId)
	local group = builtinGroups[groupId]
	return group and group.name
end

function Groups:GetBuiltinDefaultColor(groupId)
	local group = builtinGroups[groupId]
	return group and group.color
end

-- All groups (built-in + custom)
Groups.groups = {}

-- Migrate old bnetAccountID-based UIDs to battleTag-based UIDs
function Groups:MigrateFriendAssignments()
	local DB = BFL:GetModule("DB")
	if not DB then
		return
	end
	local friendGroups = DB:GetFriendGroups() -- Get ALL friendGroups
	if not friendGroups then
		return
	end

	-- Check if Battle.net migration has already been done
	local bnetMigrationDone = DB:Get("bnetUIDMigrationDone_v2") -- Changed flag name to force re-run
	local wowMigrationDone = DB:Get("wowUIDMigrationDone_v1") -- New migration for WoW friends

	if bnetMigrationDone and wowMigrationDone then
		return -- Already migrated
	end

	-- Count old-style UIDs
	local oldBnetUIDs = {}
	local wowUIDsToMigrate = {}
	local totalMappings = 0

	for uid, groups in pairs(friendGroups) do
		-- Skip numeric array indices (corrupted data)
		if type(uid) == "string" then
			totalMappings = totalMappings + 1

			-- Battle.net: Old format "bnet_12345" where 12345 is numeric
			if not bnetMigrationDone and uid:match("^bnet_%d+$") then
				table.insert(oldBnetUIDs, uid)
			end

			-- WoW: Old format "wow_Name" without realm
			if not wowMigrationDone and uid:match("^wow_[^%-]+$") then
				-- Extract character name (without "wow_" prefix)
				local charName = uid:sub(5)
				-- Only migrate if name doesn't look like it already has realm (no "-")
				if not charName:find("-") then
					table.insert(wowUIDsToMigrate, { oldUID = uid, charName = charName, groups = groups })
				end
			end
		end
	end

	-- Debug output
	-- Use BFL:DebugPrint to avoid spamming the user on every reload
	BFL:DebugPrint(BFL.L.MIGRATION_DEBUG_TOTAL .. " " .. totalMappings)
	if not bnetMigrationDone then
		BFL:DebugPrint(BFL.L.MIGRATION_DEBUG_BNET .. " " .. #oldBnetUIDs)
	end
	if not wowMigrationDone then
		BFL:DebugPrint(BFL.L.MIGRATION_DEBUG_WOW .. " " .. #wowUIDsToMigrate)
	end

	-- Migrate Battle.net UIDs
	if not bnetMigrationDone then
		if #oldBnetUIDs > 0 and not BFL.IsForever then
			-- Remove old-style UIDs (they are now invalid and can't be migrated)
			for _, uid in ipairs(oldBnetUIDs) do
				DB:SetFriendGroups(uid, nil) -- Remove assignment
			end

			-- Inform user about the migration
			print("|cff00ff00BetterFriendlist:|r " .. BFL.L.MIGRATION_BNET_UPDATED)
			print("|cffff8800Note:|r " .. BFL.L.MIGRATION_BNET_REASSIGN)
			print("|cffaaaaaa" .. BFL.L.MIGRATION_BNET_REASON .. "|r")
		end
		-- Fix: Always set done flag even if 0 items found
		DB:Set("bnetUIDMigrationDone_v2", true)
	end

	-- Migrate WoW UIDs (add realm)
	if not wowMigrationDone then
		local markWoWDone = false

		if #wowUIDsToMigrate > 0 then
			local playerRealm = GetNormalizedRealmName()
			local migrated = 0

			if playerRealm and playerRealm ~= "" then
				for _, entry in ipairs(wowUIDsToMigrate) do
					local newUID = "wow_" .. entry.charName .. "-" .. playerRealm

					-- Copy groups to new UID
					DB:SetFriendGroups(newUID, entry.groups)

					-- Remove old UID
					DB:SetFriendGroups(entry.oldUID, nil)

					migrated = migrated + 1
				end

				print("|cff00ff00BetterFriendlist:|r " .. string.format(BFL.L.MIGRATION_WOW_RESULT, migrated))
				print("|cffaaaaaa" .. BFL.L.MIGRATION_WOW_FORMAT .. "|r")
				markWoWDone = true
			else
				print("|cffff8800BetterFriendlist:|r " .. BFL.L.MIGRATION_WOW_FAIL)
				-- Do not mark as done, try again later when realm is available
			end
		else
			-- Nothing to migrate, mark as done
			markWoWDone = true
		end

		if markWoWDone then
			DB:Set("wowUIDMigrationDone_v1", true)
		end
	end
end

-- Smart migration for WoW friends (v2) - Fixes missing realm in UIDs
function Groups:RunSmartMigration()
	local DB = BFL:GetModule("DB")
	if not DB then
		return
	end

	-- Check if already done
	if DB:Get("wowUIDMigrationDone_v2") then
		return
	end

	-- We need friend list data to be loaded
	local numFriends = (BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0)
	if not numFriends or numFriends == 0 then
		-- Try again later when list updates
		-- Prevent multiple registrations
		if not self.migrationListenerRegistered then
			BFL:RegisterEventCallback("FRIENDLIST_UPDATE", function()
				self:RunSmartMigration()
			end)
			self.migrationListenerRegistered = true
		end
		return
	end

	-- Perform migration
	local friendGroups = DB:GetFriendGroups()
	if not friendGroups then
		return
	end

	local changesMade = false

	-- Build a lookup of Name -> {FullNames...} from current friend list
	local nameLookup = {}
	for i = 1, numFriends do
		local info = BFL.GetWoWFriendInfoByIndex(i)
		if info and info.name then
			-- Normalize to ensure we have the full Name-Realm format
			local normalized = BFL:NormalizeWoWFriendName(info.name)
			if normalized then
				-- Only remove a realm suffix. Forever surnames remain part of the
				-- unique identity and therefore of the migration lookup key.
				local shortName = BFL.GetPlayerNameWithoutRealm
					and BFL.GetPlayerNameWithoutRealm(normalized)
					or normalized:match("^([^%-]+)")
				if shortName then
					nameLookup[shortName] = nameLookup[shortName] or {}
					table.insert(nameLookup[shortName], normalized)
				end
			end
		end
	end

	-- Check for old UIDs in database
	for uid, groups in pairs(friendGroups) do
		-- Look for "wow_Name" where Name has no hyphen
		if type(uid) == "string" and uid:match("^wow_[^%-]+$") then
			local shortName = uid:sub(5) -- Remove "wow_" prefix

			-- Check if we have EXACTLY ONE match in the friend list
			local matches = nameLookup[shortName]
			if matches and #matches == 1 then
				local correctFullName = matches[1] -- e.g. "Copium-Mal'Ganis"
				local newUID = "wow_" .. correctFullName

				-- Only migrate if the new UID is actually different (it should be, since old had no hyphen)
				if newUID ~= uid then
					-- Check if target already has groups (safety check)
					local existing = DB:GetFriendGroups(newUID)
					if not existing or #existing == 0 then
						print(
							"|cff00ff00BetterFriendlist:|r "
								.. string.format(BFL.L.MIGRATION_SMART_MIGRATING, shortName, correctFullName)
						)
						DB:SetFriendGroups(newUID, groups)
						DB:SetFriendGroups(uid, nil)
						changesMade = true
					end
				end
			end
		end
	end

	if changesMade then
		BFL:ForceRefreshFriendsList()
	end

	-- Mark as done
	DB:Set("wowUIDMigrationDone_v2", true)
end

-- Snapshot update: Explicitly set count/arrow colors to group color to disable implicit inheritance
function Groups:RunColorSnapshotMigration()
	local DB = BFL:GetModule("DB")
	if not DB then
		return
	end

	if DB:Get("colorSnapshotMigrationDone") then
		return
	end

	-- We iterate through valid groups in DB
	local modificationMade = false

	-- Snapshot Custom Groups
	local customGroups = DB:GetCustomGroups()
	if customGroups then
		for groupId, groupInfo in pairs(customGroups) do
			-- Check if specific colors are missing in DB
			local groupCountColors = DB:Get("groupCountColors") or {}
			local groupArrowColors = DB:Get("groupArrowColors") or {}

			-- If countColor is missing, snapshot current Group Color (or default Gold)
			if not groupCountColors[groupId] then
				-- Get current group color
				local groupColors = DB:Get("groupColors") or {}
				local currentColor = groupColors[groupId] or { r = 1.0, g = 0.82, b = 0.0, a = 1 }
				local currentAlpha = currentColor.a or 1

				-- Save snapshot
				groupCountColors[groupId] =
					{ r = currentColor.r, g = currentColor.g, b = currentColor.b, a = currentAlpha }
				DB:Set("groupCountColors", groupCountColors)
				modificationMade = true
			end

			-- If arrowColor is missing
			if not groupArrowColors[groupId] then
				local groupColors = DB:Get("groupColors") or {}
				local currentColor = groupColors[groupId] or { r = 1.0, g = 0.82, b = 0.0, a = 1 }
				local currentAlpha = currentColor.a or 1

				groupArrowColors[groupId] =
					{ r = currentColor.r, g = currentColor.g, b = currentColor.b, a = currentAlpha }
				DB:Set("groupArrowColors", groupArrowColors)
				modificationMade = true
			end
		end
	end

	-- Also handle Built-in Groups (Favorites, etc) if they have custom colors set
	-- (Actually built-in groups usually don't have custom colors unless overridden, which is handled via groupColors)
	local builtinIds = { "favorites", "ingame", "recentlyadded", "nogroup" }
	for _, groupId in ipairs(builtinIds) do
		local groupCountColors = DB:Get("groupCountColors") or {}
		local groupArrowColors = DB:Get("groupArrowColors") or {}

		if not groupCountColors[groupId] then
			local groupColors = DB:Get("groupColors") or {}
			-- Default for favorites/ingame is Gold, nogroup is Gray
			local defaultColor = (groupId == "nogroup") and { r = 0.5, g = 0.5, b = 0.5, a = 1 }
				or { r = 1.0, g = 0.82, b = 0.0, a = 1 }
			local currentColor = groupColors[groupId] or defaultColor

			groupCountColors[groupId] =
				{ r = currentColor.r, g = currentColor.g, b = currentColor.b, a = currentColor.a or 1 }
			DB:Set("groupCountColors", groupCountColors)
			modificationMade = true
		end

		if not groupArrowColors[groupId] then
			local groupColors = DB:Get("groupColors") or {}
			local defaultColor = (groupId == "nogroup") and { r = 0.5, g = 0.5, b = 0.5, a = 1 }
				or { r = 1.0, g = 0.82, b = 0.0, a = 1 }
			local currentColor = groupColors[groupId] or defaultColor

			groupArrowColors[groupId] =
				{ r = currentColor.r, g = currentColor.g, b = currentColor.b, a = currentColor.a or 1 }
			DB:Set("groupArrowColors", groupArrowColors)
			modificationMade = true
		end
	end

	if modificationMade then
		BFL:DebugPrint("Color Snapshot Migration applied.")
	end

	DB:Set("colorSnapshotMigrationDone", true)
end

function Groups:Initialize()
	-- Reset groups table to prevent stale data from persisting across re-initializations
	-- (e.g., after settings import where custom groups may have changed)
	wipe(self.groups)

	-- Localize built-in group names
	if BFL.L then
		builtinGroups.favorites.name = BFL.L.GROUP_FAVORITES
		builtinGroups.ingame.name = BFL.L.GROUP_INGAME
		builtinGroups.recentlyadded.name = BFL.L.GROUP_RECENTLY_ADDED or "Recently Added"
		builtinGroups.nogroup.name = BFL.L.GROUP_NO_GROUP
	end

	-- Copy built-in groups
	for id, data in pairs(builtinGroups) do
		if not data.ruleset or BFL.IsMainline then
			if data.ruleset then
				local label = BFL.L and BFL.L[rulesetLabels[data.ruleset]]
				data.name = label or data.ruleset
			end
			self.groups[id] = CopyTable(data)
		end
	end

	-- Load custom groups from database
	local DB = BFL:GetModule("DB")
	if not DB or not BetterFriendlistDB then
		-- DB not ready yet, skip initialization
		return
	end

	-- Load built-in group overrides
	local overrides = DB:Get("builtinGroupOverrides", {})
	for groupId, overrideData in pairs(overrides) do
		if self.groups[groupId] then
			if overrideData.name then
				self.groups[groupId].name = overrideData.name
			end
		end
	end

	-- Migrate old bnetAccountID-based friend assignments to battleTag-based
	-- Using pcall to prevent migration errors from blocking initialization
	local NoteSync = BFL:GetModule("NoteSync")
	local previousImport = NoteSync and NoteSync.isImporting
	if NoteSync then NoteSync.isImporting = true end
	local status, err = pcall(function()
		self:MigrateFriendAssignments()
	end)
	if not status then
		BFL:DebugPrint("Error in MigrateFriendAssignments: " .. tostring(err))
	end

	-- Run smart migration for WoW friends (v2)
	status, err = pcall(function()
		self:RunSmartMigration()
	end)
	if not status then
		BFL:DebugPrint("Error in RunSmartMigration: " .. tostring(err))
	end

	-- Run color snapshot migration (v3) - Disable implicit inheritance
	status, err = pcall(function()
		self:RunColorSnapshotMigration()
	end)
	if not status then
		BFL:DebugPrint("Error in RunColorSnapshotMigration: " .. tostring(err))
	end
	if NoteSync then NoteSync.isImporting = previousImport end

	local customGroups = DB:GetCustomGroups()
	if customGroups then
		for groupId, groupInfo in pairs(customGroups) do
			self.groups[groupId] = {
				id = groupId,
				name = groupInfo.name,
				collapsed = groupInfo.collapsed or false,
				builtin = false,
				order = groupInfo.order or 50,
				color = { r = 1.0, g = 0.82, b = 0.0 }, -- Default gold
				icon = "Interface\\FriendsFrame\\UI-Toast-ChatInviteIcon",
			}
		end
	end

	-- Load collapsed states
	for groupId, groupData in pairs(self.groups) do
		local collapsed = DB:GetGroupState(groupId)
		if collapsed ~= nil then
			groupData.collapsed = collapsed
		end
	end

	-- Apply custom group colors from settings
	local groupColors = DB:Get("groupColors")
	if groupColors and type(groupColors) == "table" then
		for groupId, color in pairs(groupColors) do
			if self.groups[groupId] and color.r and color.g and color.b then
				self.groups[groupId].color = { r = color.r, g = color.g, b = color.b, a = color.a or 1 }
			end
		end
	end

	-- Apply custom group count colors
	local groupCountColors = DB:Get("groupCountColors")
	if groupCountColors and type(groupCountColors) == "table" then
		for groupId, color in pairs(groupCountColors) do
			if self.groups[groupId] and color.r and color.g and color.b then
				self.groups[groupId].countColor = { r = color.r, g = color.g, b = color.b, a = color.a or 1 }
			end
		end
	end

	-- Apply custom group arrow colors
	local groupArrowColors = DB:Get("groupArrowColors")
	if groupArrowColors and type(groupArrowColors) == "table" then
		for groupId, color in pairs(groupArrowColors) do
			if self.groups[groupId] and color.r and color.g and color.b then
				self.groups[groupId].arrowColor = { r = color.r, g = color.g, b = color.b, a = color.a or 1 }
			end
		end
	end

	-- Ensure all groups have countColor/arrowColor (fallback to group color)
	for groupId, groupData in pairs(self.groups) do
		if not groupData.countColor and groupData.color then
			groupData.countColor =
				{ r = groupData.color.r, g = groupData.color.g, b = groupData.color.b, a = groupData.color.a or 1 }
		end
		if not groupData.arrowColor and groupData.color then
			groupData.arrowColor =
				{ r = groupData.color.r, g = groupData.color.g, b = groupData.color.b, a = groupData.color.a or 1 }
		end
	end

	-- Apply saved group order from settings
	local savedOrder = DB:Get("groupOrder")
	if savedOrder and type(savedOrder) == "table" and #savedOrder > 0 then
		-- Apply order from saved settings
		for i, groupId in ipairs(savedOrder) do
			if self.groups[groupId] then
				self.groups[groupId].order = i
			end
		end
		-- Groups not in saved order get high order values
		for groupId, groupData in pairs(self.groups) do
			local found = false
			for _, savedId in ipairs(savedOrder) do
				if savedId == groupId then
					found = true
					break
				end
			end
			if not found then
				groupData.order = 1000 + #savedOrder
			end
		end
	end

	-- DEFENSIVE: Clean up ghost and built-in group entries in friendGroups.
	-- Built-in groups are derived dynamically and must never be persisted as assignments.
	if BetterFriendlistDB.friendGroups then
		local cleanedCount = 0
		for uid, groups in pairs(BetterFriendlistDB.friendGroups) do
			if type(groups) == "table" then
				for i = #groups, 1, -1 do
					local gid = groups[i]
					local group = type(gid) == "string" and self.groups[gid]
					-- A valid assignment must reference a loaded custom group.
					if not group or group.builtin then
						table.remove(groups, i)
						cleanedCount = cleanedCount + 1
					end
				end
				-- Clean up empty friend entries
				if #groups == 0 then
					BetterFriendlistDB.friendGroups[uid] = nil
				end
			else
				-- Invalid entry (not a table), remove it
				BetterFriendlistDB.friendGroups[uid] = nil
				cleanedCount = cleanedCount + 1
			end
		end
		if cleanedCount > 0 then
			-- BFL:DebugPrint("|cffff8800[Groups]|r Cleaned " .. cleanedCount .. " ghost group entries from friendGroups")
		end
	end
end

-- Get all groups
function Groups:GetAll()
	-- Check if DB is initialized before checking settings
	local DB = BFL:GetModule("DB")
	if not DB or not BetterFriendlistDB then
		-- DB not yet initialized, return all groups including favorites
		return self.groups
	end

	local showFavorites = DB:Get("showFavoritesGroup", true)
	local enableInGame = DB:Get("enableInGameGroup", false)
	local enableRecentlyAdded = DB:Get("enableRecentlyAddedGroup", false)
	local enableRulesets = BFL.IsMainline and DB:Get("enableRulesetGroups", false)

	-- Filter out hidden built-in groups
	if not showFavorites or not enableInGame or not enableRecentlyAdded or (BFL.IsMainline and not enableRulesets) then
		local filtered = {}
		for id, group in pairs(self.groups) do
			local keep = true
			if id == "favorites" and not showFavorites then
				keep = false
			end
			if id == "ingame" and not enableInGame then
				keep = false
			end
			if id == "recentlyadded" and not enableRecentlyAdded then
				keep = false
			end

			if keep and (not group.ruleset or enableRulesets) then
				filtered[id] = group
			end
		end
		return filtered
	end

	return self.groups
end

-- Shared default for manual and Smart Group headers. Each saved swatch
-- overrides only its own channel, including explicitly selected white.
local defaultGroupColor = { r = 1, g = 0.82, b = 0, a = 1 }
local function ApplySmartColors(group, id)
	local db = BetterFriendlistDB
	group.color = db.groupColors and db.groupColors[id] or defaultGroupColor
	group.countColor = db.groupCountColors and db.groupCountColors[id] or defaultGroupColor
	group.arrowColor = db.groupArrowColors and db.groupArrowColors[id] or defaultGroupColor
	return group
end

function Groups:GetHeaderStyle(id)
	if self.groups[id] then return self.groups[id] end
	if type(id) == "string" and id:sub(1, 6) == "smart:" then
		return ApplySmartColors({}, id)
	end
end

-- Group order is shared by the settings, roster and detailed broker.
-- The settings catalog includes empty groups and tags eligible for either surface.
function Groups:GetDisplayGroups(surface)
	local groups = {}
	for id, group in pairs(self:GetAll()) do groups[id] = group end
	groups.nogroup = groups.nogroup or builtinGroups.nogroup
	local tags = BFL:GetModule("FriendTags")
	local tagIds
	if tags then
		local tagGroups
		tagGroups, tagIds = tags:GetDynamicGroups(surface)
		for _, group in ipairs(tagGroups) do groups[group.id] = group end
	end
	-- Project saved filters into display groups only. GetAll(), Get() and the
	-- manual assignment menus must never expose a writable smart membership.
	local registry = BFL:GetModule("FilterSortRegistry")
	local plans = registry and registry.GetSmartGroupPlans and registry:GetSmartGroupPlans()
	if plans then
		local states = BetterFriendlistDB.groupStates
		for i, plan in ipairs(plans) do
			local id = "smart:" .. plan.id
			if not groups[id] then
				groups[id] = ApplySmartColors({
					id = id, name = plan.name, icon = plan.icon, order = 950 + i / 1000,
					builtin = true, virtualSmartGroup = true, smartFilterId = plan.id, smartPlan = plan,
					collapsed = states and states[id] == true or false,
				}, id)
			end
		end
	end
	return groups, tagIds
end

function Groups:OpenSmartGroupFilter(filterId)
	local settings = BFL:GetModule("Settings")
	if settings and settings:LoadReview() then return settings:OpenSmartGroupFilter(filterId) end
end

-- Keep order and appearance across temporary opt-outs and cross-client switches.
-- Only deleting the owning filter retires its personal display preferences.
function Groups:RemoveSmartGroupState(filterId)
	local db = BetterFriendlistDB
	if not db or type(filterId) ~= "string" then return end
	local id = "smart:" .. filterId
	for _, key in ipairs({ "groupStates", "groupHeaderBackgrounds", "groupColors", "groupCountColors", "groupArrowColors" }) do
		if type(db[key]) == "table" then db[key][id] = nil end
	end
	local order = db.groupOrder
	if type(order) == "table" then
		for i = #order, 1, -1 do
			if order[i] == id then table.remove(order, i) end
		end
	end
end

function Groups:SetTagGroupsCollapsed(collapsed, except)
	local tags = BFL:GetModule("FriendTags")
	if not tags or not tags.GetDynamicGroups then return false end
	local db, changed = BFL:GetModule("DB"), false
	for _, group in ipairs(tags:GetDynamicGroups()) do
		if group.id ~= except and group.collapsed ~= collapsed then
			db:SetGroupState(group.id, collapsed)
			changed = true
		end
	end
	return changed
end

function Groups:SetSmartGroupsCollapsed(collapsed, except)
	local registry = BFL:GetModule("FilterSortRegistry")
	local plans = registry and registry.GetSmartGroupPlans and registry:GetSmartGroupPlans()
	if not plans then return false end
	local db, changed = BFL:GetModule("DB"), false
	local states = BetterFriendlistDB.groupStates
	for _, plan in ipairs(plans) do
		local id = "smart:" .. plan.id
		if id ~= except and (states[id] == true) ~= collapsed then
			db:SetGroupState(id, collapsed)
			changed = true
		end
	end
	return changed
end

function Groups:GetDisplayOrder(groups, surface)
	local catalog = surface == "broker" and self:GetDisplayGroups() or groups
	local db = BFL:GetModule("DB")
	local saved = db and db:Get("groupOrder") or {}
	local rank, ordered = {}, {}
	for _, id in ipairs(saved) do
		local group = catalog[id]
		if group and not rank[id] then
			ordered[#ordered + 1] = group
			rank[id] = #ordered
		end
	end
	local remaining = {}
	for id, group in pairs(catalog) do
		if not rank[id] then remaining[#remaining + 1] = group end
	end
	table.sort(remaining, function(a, b)
		local aOrder, bOrder = a.order or 999, b.order or 999
		if a.id == "nogroup" or b.id == "nogroup" then return b.id == "nogroup" end
		if aOrder ~= bOrder then return aOrder < bOrder end
		if (a.tagRank or 0) ~= (b.tagRank or 0) then return (a.tagRank or 0) < (b.tagRank or 0) end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)

	-- Keep the default fallback at the end when new groups become available.
	-- A previously saved non-final fallback still honors the player's position.
	local last = ordered[#ordered]
	if last and last.id == "nogroup" then table.remove(ordered) end
	for _, group in ipairs(remaining) do ordered[#ordered + 1] = group end
	if last and last.id == "nogroup" then ordered[#ordered + 1] = last end
	-- Section slots are part of the shared priority. The editor owns the order
	-- of the sections in those slots and of the tags inside each section.
	local slots, sections, byId = {}, {}, {}
	for _, group in ipairs(ordered) do
		local section = group.tagSection
		if section then
			local block = byId[section.id]
			if not block then
				block = { tagSection = section, members = {} }
				byId[section.id] = block
				sections[#sections + 1] = block
				slots[#slots + 1] = block
			end
			block.members[#block.members + 1] = group
		else
			slots[#slots + 1] = group
		end
	end
	table.sort(sections, function(a, b) return a.tagSection.rank < b.tagSection.rank end)

	local rows, sectionIndex = {}, 1
	wipe(ordered)
	wipe(rank)
	local function Add(group)
		if groups[group.id] then
			ordered[#ordered + 1] = group
			rank[group.id] = #ordered
		end
	end
	for _, slot in ipairs(slots) do
		if slot.tagSection then
			local block = sections[sectionIndex]
			sectionIndex = sectionIndex + 1
			table.sort(block.members, function(a, b) return a.tagRank < b.tagRank end)
			for _, group in ipairs(block.members) do Add(group) end
			rows[#rows + 1] = block
		else
			Add(slot)
			rows[#rows + 1] = slot
		end
	end
	return ordered, rank, rows
end

function Groups:MoveOrderEntry(entries, source, target, after)
	if source == target then return false end
	local sourceIndex, targetIndex
	for index, entry in ipairs(entries) do
		if entry == source then sourceIndex = index end
		if entry == target then targetIndex = index end
	end
	if not (sourceIndex and targetIndex) then return false end
	local insertIndex = targetIndex + (after and 1 or 0) - (sourceIndex < targetIndex and 1 or 0)
	if insertIndex == sourceIndex then return false end
	table.insert(entries, insertIndex, table.remove(entries, sourceIndex))
	return true
end

function Groups:SaveOrderRows(rows)
	local ordered = {}
	for _, row in ipairs(rows) do
		if row.tagSection and row.members then
			for _, group in ipairs(row.members) do ordered[#ordered + 1] = group end
		else
			ordered[#ordered + 1] = row
		end
	end
	self:SaveDisplayOrder(ordered)
	local tags = BFL:GetModule("FriendTags")
	if tags then tags:SaveDynamicGroupOrder(rows) end
end

function Groups:SaveDisplayOrder(ordered)
	local db = BFL:GetModule("DB")
	local visible, order = {}, {}
	for _, group in ipairs(ordered) do visible[group.id] = true end
	local index = 1
	-- Preserve priority slots for groups hidden by another setting or client.
	for _, id in ipairs(db:Get("groupOrder") or {}) do
		if not visible[id] then
			order[#order + 1] = id
		elseif ordered[index] then
			order[#order + 1] = ordered[index].id
			index = index + 1
		end
	end
	for i = index, #ordered do order[#order + 1] = ordered[i].id end
	local previousVersion = BFL.SettingsVersion
	db:Set("groupOrder", order)
	local list = BFL:GetModule("FriendsList")
	if list and list.PreserveRosterForDisplaySettings then
		list:PreserveRosterForDisplaySettings(previousVersion)
	end
end

function Groups:KeepHighestGroup(ids, rank)
	local highest
	for _, id in ipairs(ids) do
		if rank[id] and (not highest or rank[id] < rank[highest]) then highest = id end
	end
	wipe(ids)
	if highest then ids[1] = highest end
end

-- Get a specific group
function Groups:Get(groupId)
	return self.groups[groupId]
end

-- Note migrations use names from manually assigned groups and older built-ins.
function Groups:GetGroupIdByName(groupName)
	if type(groupName) ~= "string" then return nil end
	local lowerName = groupName:lower()
	for groupId, groupData in pairs(self.groups) do
		if not groupData.ruleset and groupData.name and groupData.name:lower() == lowerName then
			return groupId
		end
	end
	return nil
end

-- Validate if a group name can be used
function Groups:ValidateGroupName(groupName, currentGroupId)
	if not groupName or groupName:gsub("%s+", "") == "" then
		return false, BFL.L.ERROR_GROUP_NAME_EMPTY or "Group name cannot be empty"
	end

	local lowerName = groupName:lower()

	-- Ruleset names are independent of manually assigned groups.
	local currentGroup = self.groups[currentGroupId]
	local isRuleset = currentGroup and currentGroup.ruleset ~= nil or false
	for id, group in pairs(self.groups) do
		if id ~= currentGroupId and (group.ruleset ~= nil) == isRuleset then
			if group.name and group.name:lower() == lowerName then
				return false, BFL.L.ERROR_GROUP_EXISTS or "Group already exists"
			end
		end
	end

	-- For creation (no currentGroupId), we also need to check if the generated ID is available
	-- because Create() uses deterministic IDs based on name.
	if not currentGroupId then
		-- Generate unique ID from name (same logic as Create)
		local potentialId = "custom_" .. groupName:gsub("%s+", "_"):lower()
		local existingGroup = self.groups[potentialId]

		if existingGroup then
			-- ID collision! Even if names are different (e.g. existing group was renamed away from this name)
			-- we can't create a new group with this name because the ID slot is taken.
			return false, BFL.L.ERROR_GROUP_EXISTS or "Group already exists"
		end
	end

	return true
end

-- Create a new custom group
function Groups:Create(groupName)
	if not groupName or groupName == "" then
		return false, BFL.L.ERROR_GROUP_NAME_EMPTY
	end

	-- Generate unique ID from name
	local groupId = "custom_" .. groupName:gsub("%s+", "_"):lower()

	-- Check if group already exists
	if self.groups[groupId] then
		return false, BFL.L.ERROR_GROUP_EXISTS
	end

	-- Find next order value (place custom groups between Favorites and No Group)
	local maxOrder = 1
	for id, groupData in pairs(self.groups) do
		-- Count all groups EXCEPT "nogroup" so we append after the last "content" group
		-- This fixes the bug where "ingame" group was ignored in the calculation
		if id ~= "nogroup" and not groupData.ruleset then
			maxOrder = math.max(maxOrder, groupData.order or 1)
		end
	end

	-- Create group
	self.groups[groupId] = {
		id = groupId,
		name = groupName,
		collapsed = false,
		builtin = false,
		order = maxOrder + 1,
		color = CopyTable(defaultGroupColor),
		icon = "Interface\\FriendsFrame\\UI-Toast-ChatInviteIcon",
	}

	-- Save to database
	local DB = BFL:GetModule("DB")
	DB:SaveCustomGroup(groupId, {
		name = groupName,
		collapsed = false,
		order = maxOrder + 1,
	})

	-- Initialize color snapshot (Default Gold)
	local defaultColor = defaultGroupColor

	local groupCountColors = DB:Get("groupCountColors") or {}
	groupCountColors[groupId] = { r = defaultColor.r, g = defaultColor.g, b = defaultColor.b, a = defaultColor.a }
	DB:Set("groupCountColors", groupCountColors)

	local groupArrowColors = DB:Get("groupArrowColors") or {}
	groupArrowColors[groupId] = { r = defaultColor.r, g = defaultColor.g, b = defaultColor.b, a = defaultColor.a }
	DB:Set("groupArrowColors", groupArrowColors)

	self.groups[groupId].countColor = { r = defaultColor.r, g = defaultColor.g, b = defaultColor.b, a = defaultColor.a }
	self.groups[groupId].arrowColor = { r = defaultColor.r, g = defaultColor.g, b = defaultColor.b, a = defaultColor.a }

	-- Refresh Settings UI if open
	local Settings = BFL:GetModule("Settings")
	if Settings and BetterFriendlistSettingsFrame and BetterFriendlistSettingsFrame:IsShown() then
		Settings:RefreshGroupList()
	end

	return true, groupId
end

-- Create a new custom group with specific order (for migration)
function Groups:CreateWithOrder(groupName, orderValue)
	if not groupName or groupName == "" then
		return false, BFL.L.ERROR_GROUP_NAME_EMPTY
	end

	-- Generate unique ID from name
	local groupId = "custom_" .. groupName:gsub("%s+", "_"):lower()

	-- Check if group already exists
	if self.groups[groupId] then
		return false, BFL.L.ERROR_GROUP_EXISTS
	end

	-- Create group with specified order
	self.groups[groupId] = {
		id = groupId,
		name = groupName,
		collapsed = false,
		builtin = false,
		order = orderValue,
		color = CopyTable(defaultGroupColor),
		icon = "Interface\\FriendsFrame\\UI-Toast-ChatInviteIcon",
	}

	-- Save to database
	local DB = BFL:GetModule("DB")
	DB:SaveCustomGroup(groupId, {
		name = groupName,
		collapsed = false,
		order = orderValue,
	})

	-- Initialize color snapshot (Default Gold)
	local defaultColor = defaultGroupColor

	local groupCountColors = DB:Get("groupCountColors") or {}
	groupCountColors[groupId] = { r = defaultColor.r, g = defaultColor.g, b = defaultColor.b, a = defaultColor.a }
	DB:Set("groupCountColors", groupCountColors)

	local groupArrowColors = DB:Get("groupArrowColors") or {}
	groupArrowColors[groupId] = { r = defaultColor.r, g = defaultColor.g, b = defaultColor.b, a = defaultColor.a }
	DB:Set("groupArrowColors", groupArrowColors)

	self.groups[groupId].countColor = { r = defaultColor.r, g = defaultColor.g, b = defaultColor.b, a = defaultColor.a }
	self.groups[groupId].arrowColor = { r = defaultColor.r, g = defaultColor.g, b = defaultColor.b, a = defaultColor.a }

	-- Refresh Settings UI if open
	local Settings = BFL:GetModule("Settings")
	if Settings and BetterFriendlistSettingsFrame and BetterFriendlistSettingsFrame:IsShown() then
		Settings:RefreshGroupList()
	end

	return true, groupId
end

-- Rename a custom group
function Groups:Rename(groupId, newName)
	if not groupId or not newName or newName == "" then
		return false, BFL.L.ERROR_INVALID_GROUP_NAME
	end

	-- Verify name validity using our centralized validator
	local isValid, errorMsg = self:ValidateGroupName(newName, groupId)
	if not isValid then
		return false, errorMsg
	end

	local group = self.groups[groupId]
	if not group then
		return false, BFL.L.ERROR_GROUP_NOT_EXIST
	end

	-- Update in memory
	group.name = newName

	local DB = BFL:GetModule("DB")

	if group.builtin then
		-- Save override for built-in group
		local overrides = DB:Get("builtinGroupOverrides", {})
		overrides[groupId] = overrides[groupId] or {}
		overrides[groupId].name = newName
		DB:Set("builtinGroupOverrides", overrides)
	else
		-- Update custom group in database
		local groupInfo = DB:GetCustomGroup(groupId)
		if groupInfo then
			groupInfo.name = newName
			DB:SaveCustomGroup(groupId, groupInfo)
		end
		local NoteSync = BFL:GetModule("NoteSync")
		if NoteSync then NoteSync:OnGroupRenamed(groupId) end
	end

	-- Refresh Settings UI if open
	local Settings = BFL:GetModule("Settings")
	if Settings and BetterFriendlistSettingsFrame and BetterFriendlistSettingsFrame:IsShown() then
		Settings:RefreshGroupList()
	end

	return true
end

-- Set group color (Fix #34: Added alpha support)
function Groups:SetColor(groupId, r, g, b, a)
	if not groupId or not r or not g or not b then
		return false, BFL.L.ERROR_INVALID_PARAMS
	end

	local group = self.groups[groupId]
	if not group then
		return false, BFL.L.ERROR_GROUP_NOT_EXIST
	end

	-- Fix #34: Default alpha to 1 if not provided
	local alpha = a or 1

	-- Update in memory
	group.color = { r = r, g = g, b = b, a = alpha }

	local DB = BFL:GetModule("DB")

	-- Save to database (same structure for built-in and custom)
	local groupColors = DB:Get("groupColors", {})
	groupColors[groupId] = { r = r, g = g, b = b, a = alpha }
	DB:Set("groupColors", groupColors)

	-- Refresh Settings UI if open
	local Settings = BFL:GetModule("Settings")
	if Settings and BetterFriendlistSettingsFrame and BetterFriendlistSettingsFrame:IsShown() then
		Settings:RefreshGroupList()
	end

	return true
end

function Groups:GetHeaderBackground(groupId)
	local db = BFL:GetModule("DB")
	local backgrounds = db and db:Get("groupHeaderBackgrounds")
	return type(backgrounds) == "table" and backgrounds[groupId] or nil
end

function Groups:SetHeaderBackground(groupId, color)
	local db = BFL:GetModule("DB")
	if not db or type(groupId) ~= "string" or self:GetHeaderBackground(groupId) == color then return end
	local backgrounds = db:Get("groupHeaderBackgrounds", {})
	backgrounds[groupId] = color
	db:Set("groupHeaderBackgrounds", backgrounds)

	local friends = BFL:GetModule("FriendsList")
	if not friends then return end
	local function UpdateHeader(frame)
		if frame.groupId == groupId and frame.elementData and frame:IsVisible() then
			friends:UpdateGroupHeaderButton(frame, frame.elementData)
		end
	end
	if friends.scrollBox and friends.scrollBox:IsVisible() then
		friends.scrollBox:ForEachFrame(function(frame)
			if frame.HeaderText then UpdateHeader(frame) end
		end)
	else
		for _, frame in ipairs(friends.classicHeaderPool or {}) do UpdateHeader(frame) end
	end
end

-- Delete a custom group
function Groups:Delete(groupId)
	if not groupId then
		return false, BFL.L.ERROR_INVALID_GROUP_ID
	end

	local group = self.groups[groupId]
	if not group then
		return false, BFL.L.ERROR_GROUP_NOT_EXIST
	end

	if group.builtin then
		return false, BFL.L.ERROR_CANNOT_DELETE_BUILTIN
	end

	-- Remove from memory
	self.groups[groupId] = nil

	-- Remove from database
	local DB = BFL:GetModule("DB")
	DB:DeleteCustomGroup(groupId)

	-- Refresh Settings UI if open
	local Settings = BFL:GetModule("Settings")
	if Settings and BetterFriendlistSettingsFrame and BetterFriendlistSettingsFrame:IsShown() then
		Settings:RefreshGroupList()
	end

	-- Remove all friend assignments to this group
	local NoteSync = BFL:GetModule("NoteSync")
	local function RemoveAssignments()
		for _, friendUID in ipairs(DB:GetAllFriendUIDs()) do
			DB:RemoveFriendFromGroup(friendUID, groupId, true)
		end
	end
	if NoteSync then NoteSync:WithGroupDefinitionChange(RemoveAssignments) else RemoveAssignments() end

	-- Force refresh friends list so removed friends appear in "No Group" immediately
	BFL:ForceRefreshFriendsList()

	return true
end

-- Toggle group collapsed state
function Groups:Toggle(groupId, suppressUpdate)
	local group = self.groups[groupId]
	if not group then
		return false
	end

	group.collapsed = not group.collapsed

	-- Save to database
	local DB = BFL:GetModule("DB")
	DB:SetGroupState(groupId, group.collapsed)

	-- Force refresh of the friends list to update UI immediately
	if not suppressUpdate then
		BFL:ForceRefreshFriendsList()
	end

	return true
end

-- Set group collapsed state (for Collapse/Expand All)
function Groups:SetCollapsed(groupId, collapsed, suppressUpdate)
	local group = self.groups[groupId]
	if not group then
		return false
	end

	group.collapsed = collapsed

	-- Save to database
	local DB = BFL:GetModule("DB")
	DB:SetGroupState(groupId, group.collapsed)

	-- Force refresh of the friends list to update UI immediately
	if not suppressUpdate then
		BFL:ForceRefreshFriendsList()
	end

	return true
end

-- Check if friend is in group
function Groups:IsFriendInGroup(friendUID, groupId)
	local DB = BFL:GetModule("DB")
	return DB:IsFriendInGroup(friendUID, groupId)
end

-- Toggle friend in group (add if not present, remove if present)
function Groups:ToggleFriendInGroup(friendUID, groupId, expectedKey)
	if not friendUID or not groupId then
		return false
	end

	-- Don't allow adding to builtin groups (except they're managed automatically)
	if self.groups[groupId] and self.groups[groupId].builtin then
		return false
	end

	local DB = BFL:GetModule("DB")

	return DB:ToggleFriendInGroup(friendUID, groupId, expectedKey)
end

-- Remove friend from group
function Groups:RemoveFriendFromGroup(friendUID, groupId)
	local DB = BFL:GetModule("DB")
	return DB:RemoveFriendFromGroup(friendUID, groupId)
end

-- Get all groups a friend is in
function Groups:GetFriendGroups(friendUID)
	local DB = BFL:GetModule("DB")
	return DB:GetFriendGroups(friendUID)
end

-- Get count of friends in a group
function Groups:GetMemberCount(groupId, friendsList)
	local count = 0
	local DB = BFL:GetModule("DB")

	for _, friend in ipairs(friendsList or {}) do
		local friendUID = self:GetFriendUID(friend)
		if friendUID then
			-- Check for built-in groups
			if groupId == "favorites" and friend.type == "bnet" and friend.isFavorite then
				count = count + 1
			elseif groupId == "nogroup" then
				-- Check if friend is in any custom group
				local inAnyGroup = false
				if friend.type == "bnet" and friend.isFavorite then
					inAnyGroup = true
				end
				if not inAnyGroup and DB:GetFriendGroups(friendUID) then
					for _, gid in ipairs(DB:GetFriendGroups(friendUID)) do
						if self.groups[gid] and not self.groups[gid].builtin then
							inAnyGroup = true
							break
						end
					end
				end
				if not inAnyGroup then
					count = count + 1
				end
			else
				-- Check for custom groups
				if DB:IsFriendInGroup(friendUID, groupId) then
					count = count + 1
				end
			end
		end
	end

	return count
end

-- Helper function to get friend unique ID
function Groups:GetFriendUID(friend)
	if not friend then
		return nil
	end
	if friend.type == "bnet" then
		local notes, account = BFL.FriendNotes, friend.accountInfo or friend
		return notes and (BFL.IsForever and notes.GetTitleFriendUID(account) or notes.GetBNetUID(account))
	else
		return "wow_" .. (friend.name or "")
	end
end

-- Expose GetFriendUID globally for backward compatibility
_G.GetFriendUID = function(friend)
	return Groups:GetFriendUID(friend)
end

-- Get sorted list of group IDs based on their configured order
-- Excludes "nogroup" by default since it's displayed separately at the end
function Groups:GetSortedGroupIds(includeNoGroup)
	local allGroups = self:GetAll()
	local sortedIds = {}

	for groupId, groupData in pairs(allGroups) do
		if includeNoGroup or groupId ~= "nogroup" then
			table.insert(sortedIds, {
				id = groupId,
				order = groupData.order or 999,
			})
		end
	end

	-- Sort by order value
	table.sort(sortedIds, function(a, b)
		return a.order < b.order
	end)

	-- Extract just the IDs in sorted order
	local result = {}
	for _, entry in ipairs(sortedIds) do
		table.insert(result, entry.id)
	end

	return result
end
