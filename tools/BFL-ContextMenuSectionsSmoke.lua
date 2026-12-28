-- Lua 5.4: lua tools/BFL-ContextMenuSectionsSmoke.lua <repo> <Forever UI source> <Classic UI source> [Retail UI source]
-- Runs the production menu generator with native queued-description helpers and
-- BFL's real UIDropDownMenu fallback. Widgets and C APIs are mocked, not live QA.
local repo, forever, classic = assert(arg[1]), assert(arg[2]), assert(arg[3])
local AddOns = dofile(repo .. "/tools/BFL-SmokeAddOns.lua")
local function read(root, path)
	local file = assert(io.open(root .. "/" .. path, "rb"))
	local content = file:read("*a"); file:close(); return content
end
local function between(source, first, last)
	local start = assert(source:find(first, 1, true), "missing anchor: " .. first)
	local finish = assert(source:find(last, start + #first, true), "missing anchor: " .. last)
	return source:sub(start, finish - 1)
end
local assertions = 0
local function check(value, message) assertions = assertions + 1; assert(value, message) end
local function equal(actual, expected, message)
	check(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local source = read(repo, "BetterFriendlist_Interactions/Modules/NativeMenuActions.lua")
local function setup(nativeRoot)
	local BFL = { L = {}, IsClassic = not nativeRoot, modules = {} }
	function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
	function BFL:GetModule(name) return self.modules[name] end
	function BFL:GetInteractionModule(name) return self:GetModule(name) end
	function BFL:IsSecret() return false end
	local env = setmetatable({ BFL = BFL, ADDON_NAME = "BetterFriendlist", UIParent = {}, SlashCmdList = {}, StaticPopupDialogs = {},
		Enum = { BattleNetFriendLevel = { BattleTag = 1, RealID = 2, Title = 3 } },
		BFL_FirstSafeText = function(...) for index = 1, select("#", ...) do local value = select(index, ...); if value then return value end end end,
		BFL_GetContextFullName = function(context) return context.name end,
		BFL_GetContextDisplayName = function(context) return context.name end,
		BFL_GetContextGUID = function(context) return context.guid end,
		BFL_GetDisplayedInviteTypeSafe = function() return "INVITE" end,
		BFL_GetInviteButtonText = function() return "Invite" end,
		AddGroupsToFriendMenu = function(_, root) root:CreateDivider(); root:CreateTitle("BetterFriendlist"); root:CreateButton("Set Nickname") end,
		CreateFrame = function() return {} end,
	}, { __index = _G })
	local function execute(content, label) return assert(load(content, "@" .. label, "t", env))("BetterFriendlist", BFL) end
	execute(read(repo, "Utils/ClassicCompat.lua"), "Utils/ClassicCompat.lua")
	execute(between(read(repo, "BetterFriendlist.lua"), "local function DisableMenuDecorationInput(",
		"-- Contacts Menu ("), "Production menu decorations")
	execute(read(repo, "Modules/NativeFriendMenu.lua"), "Modules/NativeFriendMenu.lua")
	local rows
	if nativeRoot then
		-- Execute the actual native queue, clear and insert functions, not a reimplementation.
		env.RootMenuDescriptionProxyMixin, env.MenuElementDescriptionProxyMixin = {}, {}
		env.Proxies = { ToPrivate = function(_, proxy) return proxy.private end }
		execute(between(read(AddOns(nativeRoot), "Blizzard_Menu/Menu.lua"),
			"local function ClearQueuedDescriptions(", "\n\t--[["), "Blizzard queued description insertion")
		local function proxy(kind, text)
			local value = setmetatable({ kind = kind, text = text }, { __index = env.RootMenuDescriptionProxyMixin })
			value.private = { proxy = value, items = {}, ToProxy = function(self) return self.proxy end,
				Insert = function(self, item, index) table.insert(self.items, index or #self.items + 1, item); return item end }
			function value:CreateTitle(label) return self:Insert(proxy("title", label)) end
			function value:CreateDivider() return self:Insert(proxy("divider", "")) end
			function value:CreateFrame() return self:Insert(proxy("frame")) end
			function value:AddInitializer(fn) self.initialize = fn end
			function value:AddResetter(fn) self.reset = fn end
			function value:CreateButton(label, callback)
				local button = proxy("button", label); button.callback = callback; return self:Insert(button)
			end
			function value:SetEnabled(enabled) self.enabled = enabled end
			return value
		end
		env.MenuUtil = { CreateTitle = function(text) return proxy("title", text) end,
			CreateDivider = function() return proxy("divider", "") end }
		local queueTitle, queueDivider = execute(between(read(AddOns(nativeRoot), "Blizzard_Menu/MenuUtil.lua"),
			"local function QueueDescription(", "MenuUtilPrivate.Utilities =") .. "\nreturn QueueTitle, QueueDivider", "Blizzard queue utilities")
		env.RootMenuDescriptionProxyMixin.QueueTitle, env.RootMenuDescriptionProxyMixin.QueueDivider = queueTitle, queueDivider
		env.MenuUtil.CreateContextMenu = function(owner, generator)
			local root = proxy("root"); generator(owner, root); rows = {}
			for _, item in ipairs(root.private.items) do rows[#rows + 1] = item.proxy end
		end
	else
		env.UIDropDownMenu_Initialize = function(frame, initialize) frame.initialize = initialize end
		env.ToggleDropDownMenu = function(_, _, frame)
			rows = {}
			frame.initialize(frame, 1)
		end
		env.UIDropDownMenu_AddButton = function(item)
			rows[#rows + 1] = { text = item.text, kind = item.isTitle and "title" or (item.text == "" and "divider" or "button"),
				enabled = not item.disabled, callback = item.func }
		end
	end
	for _, helper in ipairs({ "PopoutChat", "SetNote", "SetCustomTitleFriendName", "UpgradeTitleFriend", "RecentAllyNativeButtons",
		"ViewBNetFriends", "DeleteCommunityMessage", "Favorite", "RemoveFriend", "IgnoreOrBlock", "ReportButtons", "PvpReportAfk" }) do
		env["BFL_Add" .. helper .. "Button"] = function() end
	end
	env.BFL_AddRecentAllyNativeButtons, env.BFL_AddReportButtons = function() end, function() end
	env.BFL_AddSetNoteButton = function(root) root:CreateButton("Set Note") end
	env.BFL_AddFavoriteButton = function(root) root:CreateButton("Add to Favorites") end
	env.BFL_AddRemoveFriendButton = function(root) root:CreateButton("Remove Friend") end
	env.BFL_BuildCopyNameHandler = function() return function() end end
	env.BFL_FindBNetFriendData = function()
		return { invitableAccounts = { { playerGuid = "Player-42" } } }, { BuildAccountDisplay = function(_, account) return account end }
	end
	execute(between(source, "local function BFL_AddRafSummonButton(", "local function BFL_AddFavoriteButton(")
		.. between(source, "local function BFL_AddInviteButton(", "local function BFL_GetBNetAccountInfo(")
		.. between(source, "function BFL:OpenBetterFriendlistContextMenu(", "\nBFL.NativeMenuActions = "), "Production context menu and interaction actions")
	return { BFL = BFL, env = env, rows = function() return rows end, execute = execute }
end
for _, backend in ipairs({ forever, classic, false }) do
	local context = setup(backend)
	for _, fixture in ipairs({
		{ menu = "BN_FRIEND_OFFLINE", level = 3, interact = false },
		{ menu = "BN_FRIEND_OFFLINE", level = 1, interact = false },
		{ menu = "BN_FRIEND_OFFLINE", level = 2, interact = false },
		{ menu = "FRIEND_OFFLINE", interact = false },
		{ menu = "BN_FRIEND", level = 3, interact = true, invite = true },
		{ menu = "FRIEND", interact = true, invite = true },
		{ menu = "BN_FRIEND_OFFLINE", level = 3, houses = true, interact = true },
		{ menu = "FRIEND", who = true, restricted = true, interact = true, invite = true },
	}) do
		context.env.UNIT_VIEW_HOUSES = fixture.houses and "View Houses" or nil
		context.BFL.CanSendWhisper = function() return not fixture.restricted end
		context.BFL.InviteUnit = function() end
		local data = { name = "Ada Lovelace", friendLevel = fixture.level, bnetIDAccount = fixture.level and 42 or nil,
			bflWhoPlayerMenu = fixture.who }
		check(context.BFL:OpenBetterFriendlistContextMenu({}, fixture.menu, data, data.name), "The production context menu opens")
		local titles, buttons, currentSection = {}, {}, nil
		local rows = context.rows()
		for index, row in ipairs(rows) do
			if row.kind == "title" then
				titles[row.text], currentSection = true, row.text
				check(rows[index + 1] and rows[index + 1].kind == "button", "A visible section title always has a following action")
			elseif row.kind == "button" then
				buttons[row.text] = { section = currentSection, enabled = row.enabled }
			elseif index > 1 then
				check(rows[index - 1].kind ~= "divider", "No adjacent dividers are introduced")
			end
		end
		equal(titles.Interact == true, fixture.interact, "Interact appears exactly when it has visible actions")
		check(titles.Other and titles.BetterFriendlist and buttons["Set Note"] and buttons["Remove Friend"], "Other options and BFL actions remain present")
		if fixture.invite then equal(buttons.Invite.section, "Interact", "An online invite retains its section") end
		if fixture.houses then equal(buttons["View Houses"].section, "Interact", "Offline housing keeps Interact when an action really exists") end
		if fixture.who then
			equal(buttons.Whisper.enabled, false, "Who retains its restricted character-whisper action")
		else
			check(not buttons.Whisper, "the fallback friend menu leaves whispering to Blizzard's native menu")
		end
	end
end

for _, backend in ipairs({ forever, classic, false }) do
	local context = setup(backend)
	local BFL, env = context.BFL, context.env
	BFL.HasSecretValues = backend == forever
	BFL.L.MENU_TITLE, BFL.L.MENU_SET_NICKNAME, BFL.L.MENU_GROUPS = "BetterFriendlist", "Set Nickname", "Groups"
	env.L = BFL.L
	BFL:RegisterModule("FriendsList", {})
	local friends = BFL:GetModule("FriendsList")
	local first = { uid = "bnet_Twin#1234", type = "bnet", bnetAccountID = 41, battleTag = "Twin#1234",
		accountName = "Shared Name", gameAccountInfo = { playerGuid = "SharedGUID" } }
	local second = { uid = "bnet_Twin#5678", type = "bnet", bnetAccountID = 42, battleTag = "Twin#5678",
		accountName = "Shared Name", gameAccountInfo = { playerGuid = "SharedGUID" } }
	local character = { uid = "wow_Ada-Realm", type = "wow", name = "Ada-Realm" }
	local otherRealmCharacter = { uid = "wow_Ada-OtherRealm", type = "wow", name = "Ada-OtherRealm" }
	friends.friendsList = { first, second, character, otherRealmCharacter }
	function friends:GetFriendsForBackground() return self.friendsList end
	function friends:GetFriendUID(friend) return friend.uid end
	function friends:ResolveFriendByUID(uid) if uid == character.uid then return character end end
	function BFL:NormalizeWoWFriendName(name) return BFL.NormalizePlayerIdentityName(name, nil, "Realm") end
	env.GetFriendsList = function() return friends end
	env.GetGroups = function() end
	env.BFL_AddGroupMembershipButtons = function() end
	env.BetterFriendlistDB = { nicknames = {}, friendGroups = {} }
	env.BFL_FindBNetFriendData = function() end
	context.execute(read(repo, "Utils/FriendNotes.lua"), "FriendNotes")
	context.execute(read(repo, "Utils/FriendActions.lua"), "FriendActions")
	context.execute(read(repo, "Modules/Database.lua"), "Database")
	context.execute(read(repo, "Modules/MenuSystem.lua"), "MenuSystem")
	BFL:GetModule("MenuSystem"):Initialize()
	local db = BFL:GetModule("DB")
	local popup
	env.StaticPopup_Show = function(_, _, _, data) popup = data end
	env.AddGroupsToFriendMenu = context.execute(
		between(read(repo, "BetterFriendlist.lua"), "local function BFL_IsOwnMenuContext(", "BFL.NativeMenuSources =")
		.. between(source, "local function BFL_SafeFieldValue(", "local function BFL_BuildCopyNameHandler(")
		.. between(source, "local function AppendContactNoteActions(", "local function AddRecentAllyOptions(")
		.. "\nreturn AddGroupsToFriendMenu", "Production nickname menu")
	local function Open(menu, data, verified)
		popup = nil
		check(BFL:OpenBetterFriendlistContextMenu({}, menu, data, data.name, verified), "Opens the friend menu")
		for _, row in ipairs(context.rows()) do
			if row.text == "Set Nickname" then
				row.callback()
				return popup
			end
		end
	end
	local function Rename(data, nickname, enterPressed)
		local edit = { GetText = function() return nickname end, GetParent = function() return { Hide = function() end } end }
		local dialog = env.StaticPopupDialogs.BETTER_FRIENDLIST_SET_NICKNAME
		if enterPressed then dialog.EditBoxOnEnterPressed(edit, data) else dialog.OnAccept({ EditBox = edit }, data) end
	end
	BFL.ForceRefreshFriendsList = function() end
	local edit = Open("BN_FRIEND", { bnetIDAccount = 41, name = "Shared Name", guid = "SharedGUID" })
	check(edit and edit.uid == first.uid, "An account ID resolves the first contact regardless of shared character GUID")
	Rename(edit, "First alias")
	edit = Open("BN_FRIEND_OFFLINE", { battleTag = second.battleTag, name = "Shared Name", guid = "SharedGUID" })
	check(edit and edit.uid == second.uid, "A full BattleTag resolves the second contact regardless of shared display name")
	Rename(edit, "Second alias", true)
	equal(db:GetNickname(first.uid), "First alias", "Editing the second contact leaves the first nickname in place")
	equal(db:GetNickname(second.uid), "Second alias", "The second nickname is stored under its own BattleTag")
	check(not Open("BN_FRIEND", { bnetIDAccount = 41, battleTag = second.battleTag, name = character.name }),
		"Conflicting account identifiers cannot route a nickname edit")
	check(not Open("BN_FRIEND", { name = character.name, guid = "SharedGUID" }),
		"A Battle.net menu cannot guess the contact from a character name or GUID")
	check(Open("BN_FRIEND_OFFLINE", {}, second).uid == second.uid,
		"A verified BFL row supplies the nickname target even without native context fields")
	check(Open("FRIEND_OFFLINE", { uid = character.uid }).uid == character.uid,
		"A verified BFL-owned UID works for an ungrouped character friend")
	local function FromNativeContext(data)
		popup = nil
		BFL.CreateContextMenu({}, function(owner, root) env.AddGroupsToFriendMenu(owner, root, data) end)
		for _, row in ipairs(context.rows()) do
			if row.text == "Set Nickname" then row.callback() end
		end
		return popup and popup.uid
	end
	equal(FromNativeContext({ name = "Ada", surname = "OtherRealm", friendsList = 1 }), otherRealmCharacter.uid,
		"12.1.7 split context targets the exact friend in the native menu")
	equal(FromNativeContext({ name = "Ada", server = "OtherRealm" }), otherRealmCharacter.uid,
		"legacy split context targets the exact friend in the native menu")
	equal(context.rows()[1].kind, "divider", "Other clients keep the standard divider")
	equal(context.rows()[2].kind, "title", "Other clients keep the standard title")
	if backend == forever then
		BFL.IsForever = true
		env.NORMAL_FONT_COLOR = { GetRGBA = function() return 1, 0.82, 0, 1 end }
		env.MenuVariants = {
			CreateDivider = function() return {} end,
			CreateFontString = function()
				return {
					SetTextToFit = function(font, text) font.text = text end,
					SetTextColor = function(font, r, g, b) font.gold = r == 1 and g == 0.82 and b == 0 end,
				}
			end,
		}
		local whisper = function() end
		BFL.CreateContextMenu({}, function(owner, root)
			root:CreateButton("Whisper", whisper)
			env.AddGroupsToFriendMenu(owner, root, { bnetIDAccount = 41 }, first, true)
		end)
		local rows = context.rows()
		equal(rows[1].callback, whisper, "Forever keeps the existing Blizzard Whisper action")
		for i = 2, 3 do
			local row, frame = rows[i], {}
			equal(row.kind, "frame", "Forever decorations avoid native Smart Navigation initializers")
			function frame:SetScript(name, fn) self[name] = fn end
			function frame:EnableMouse(enabled) self.mouse = enabled end
			row.initialize(frame)
			if i == 2 then
				check(frame.divider and not frame.fontString, "The BetterFriendlist section starts with a divider")
			else
				check(frame.fontString.gold and frame.fontString.text == BFL.L.MENU_TITLE, "The section keeps its title and color")
			end
			frame.OnMouseDown = function() end -- Blizzard installs this after initialization.
			frame:OnShow()
			check(frame.mouse == false and frame.OnMouseDown == nil, "Menu decorations ignore clicks")
			row.reset(frame)
			check(not frame.OnShow and not frame.OnSizeChanged, "Pooled rows release decoration scripts")
		end
		equal(rows[4].text, "Set Nickname", "The first BetterFriendlist action follows both decorations")
	end
	BFL.StreamerMode = { IsActive = function() return true end, GetFriendMenuLabel = function() return "Masked" end }
	local label
	env.StaticPopup_Show = function(_, name, _, data) label, popup = name, data end
	Open("BN_FRIEND", { bnetIDAccount = 41, name = "Shared Name" })
	equal(label, "Masked", "The nickname dialog uses the Streamer Mode label")
	BFL.StreamerMode.IsActive = function() return false end
	BFL.StreamerMode.GetFriendMenuLabel = function(_, contact)
		if contact == first then return "5247" end
	end
	local stored, noteLabel
	BFL:RegisterModule("ContactMemory", {
		IsEnabled = function() return true end,
		ResolveContactKeyFromFriend = function(_, contact) return contact.uid end,
		GetNoteActionUID = function() end,
		CanUseNoteKey = function(_, key) return key ~= nil end,
		UpsertContact = function(_, _, record) stored = record.displayName end,
		GetContact = function() end,
		CanDisplayPrivateData = function() return true end,
		ShowNoteDialog = function(_, _, name) noteLabel = name end,
	})
	context.execute('local ContactMemory = BFL:GetModule("ContactMemory")\n'
		.. between(read(repo, "Modules/ContactMemory.lua"), "function ContactMemory:PopulateMenu(", "function ContactMemory:OpenMenu("),
		"Private note menu")
	local maskedEdit = Open("BN_FRIEND", { bnetIDAccount = 41, name = "Shared Name" })
	equal(label, "5247", "Native privacy applies to the nickname dialog even with BFL Streamer Mode off")
	equal(maskedEdit.uid, first.uid, "A masked label never becomes the nickname target")
	for _, row in ipairs(context.rows()) do
		if row.text == "Edit Private Note" then row.callback() end
	end
	equal(noteLabel, "5247", "Private note dialogs use the same masked name")
	equal(stored, "Shared Name", "Display masking never overwrites the remembered name")
	Open("BN_FRIEND", { bnetIDAccount = 42, name = "Shared Name" })
	equal(label, "Shared Name", "An unmasked contact does not inherit the previous label")
	-- A CVar can change while a menu is still open.
	BFL.StreamerMode.GetFriendMenuLabel = function(_, contact) if contact == second then return "8943" end end
	for _, row in ipairs(context.rows()) do
		if row.text == "Edit Private Note" or row.text == "Set Nickname" then row.callback() end
	end
	equal(label, "8943", "The nickname dialog uses the mask active at click time")
	equal(noteLabel, "8943", "The private note dialog uses the mask active at click time")
end

-- Native legacy rows are pooled. Tint the actual icon, then release the tint
-- before another menu reuses the same row.
local legacy=setup(false)
local env=legacy.env
env._G=env
env.unpack=table.unpack
env.UIDropDownMenu_CreateInfo=function() return {} end
env.CreateFrame=function(_,name) local f={};if name then env[name]=f end;return f end
local icons,buttons={},{}
env.UIDropDownMenu_AddButton=function(info,level)
 local listName="DropDownList"..level
 local list=env[listName]
 if not list then list={numButtons=0,GetName=function() return listName end};env[listName]=list end
 list.numButtons=list.numButtons+1
 local name=listName.."Button"..list.numButtons
 if not env[name] then
  local button={hooks={},GetName=function() return name end}
  function button:HookScript(event,fn) self.hooks[event]=fn end
  local icon={color={.6,.7,.8,1},desaturated=false}
  function icon:GetVertexColor() return table.unpack(self.color) end
  function icon:IsDesaturated() return self.desaturated end
  function icon:SetVertexColor(...) self.color={...} end
  function icon:SetDesaturated(v) self.desaturated=v end
  env[name],env[name.."Icon"]=button,icon
  buttons[level],icons[level]=button,icon
 end
 env[name].menuList=info.menuList
end
env.ToggleDropDownMenu=function(_,_,frame)
 for _,list in pairs({env.DropDownList1,env.DropDownList2}) do list.numButtons=0 end
 frame.initialize(frame,1)
end
local profile={iconType="texture",iconValue="bookmark",texture="bookmark",iconColor={r=.1,g=.8,b=.9,a=.7}}
local items={{text="External Friends",type="checkbox",iconProfile=profile}}
check(legacy.BFL.Compat.OpenSimpleContextMenu({},"TintMenu",items),"legacy tinted context menu opens")
equal(icons[1].color[3],.9,"legacy menu retains the profile's blue channel")
check(icons[1].desaturated,"legacy menu neutralizes gold source artwork like the editor")
buttons[1].hooks.OnHide(buttons[1])
equal(icons[1].color[1],.6,"closing a BFL menu restores the previous shared icon tint")
check(not icons[1].desaturated,"closing restores the previous icon saturation")
local contextFrame=legacy.BFL.Compat.CreateContextMenu({},function(_,root)
 legacy.BFL.Compat.PopulateSimpleMenu(root,{{text="Tags",children=items}})
end)
contextFrame.initialize(contextFrame,2,{{text="External Friends",icon="bookmark",BFL_MenuIconProfile=profile}})
equal(icons[2].color[3],.9,"legacy description submenus retain icon profiles")
env.DropDownList2.numButtons=0
contextFrame.initialize(contextFrame,2,{{text="Uncolored",icon="book"}})
equal(icons[2].color[1],.6,"rebuilding a visible submenu releases the old profile")
check(not icons[2].desaturated,"pooled uncolored icons do not inherit saturation")

local currentProfile
local menu=legacy.BFL.Compat.CreateContextMenu({},function(_,root)
 legacy.BFL.Compat.PopulateSimpleMenu(root,{{text="Tags",children={
  {text="Saved tint",type="checkbox",getIconProfile=function() return currentProfile end},
 }}})
end)
local children=buttons[1].menuList
currentProfile=profile
menu.initialize(menu,2,children)
equal(icons[2].color[3],.9,"opening a stored legacy submenu uses the latest icon profile")
env.DropDownList2.numButtons=0
currentProfile={iconType="texture",iconValue="bookmark"}
menu.initialize(menu,2,children)
check(not icons[2].desaturated,"reopening a stored legacy submenu applies a tint reset")
-- Run Blizzard's real checkbox initializers on each refresh. They capture the
-- initial label even if the description's text has subsequently changed.
local function selectionItem(environment)
	local count = 1
	local item = {
		type = "checkbox", text = "Team 1/2", keepShownOnClick = true, iconProfile = profile,
		checked = function() return count == 2 end,
		mixed = function() return count == 1 end,
	}
	function item.func()
		count = count == 2 and 0 or count + 1
		item.text = "Team " .. count .. "/2"
		return environment.MenuResponse and environment.MenuResponse.Refresh
	end
	return { { text = "Tags", scrollHeight = 320, children = { item } } }, item
end

local function testNativeCheckbox(root, variant)
	local context = setup(variant == "Mainline" and forever or classic)
	local api, compat = context.env, context.BFL.Compat
	context.BFL.IsClassic = variant ~= "Mainline"
	api.TextureKitConstants, api.MenuResponse = { UseAtlasSize = true }, { Refresh = 2 }
	api.GetAtlasInfo = function() return {} end
	api.MenuTemplates, api.MenuVariants = {}, {}
	local function description()
		local row = { initializers = {} }
		function row:AddInitializer(fn) table.insert(self.initializers, fn) end
		function row:SetIsSelected(fn) self.IsSelected = fn end
		function row:SetResponder(fn) self.callback = fn end
		function row:SetResponse(response) self.response = response end
		function row:SetSoundKit() end
		function row:SetCheckbox() end
		return row
	end
	api.CreateButtonDescription = description
	context.execute(between(read(root, "Blizzard_Menu/MenuTemplates.lua"), "function MenuTemplates.CreateSelectionTextures(",
		"function MenuTemplates.CreateRadio("), "Blizzard checkbox template")
	context.execute(between(read(root, "Blizzard_Menu/" .. variant .. "/MenuVariants.lua"), "function MenuVariants.CreateCheckbox(",
		"function MenuVariants.CreateRadio("), "Blizzard checkbox " .. variant)
	context.execute(between(read(root, "Blizzard_Menu/MenuUtil.lua"), "function MenuUtil.SetElementText(",
		"function MenuUtil.CreateFrame("), "Blizzard menu text")
	local submenu, row = {}, nil
	local scroll, observer, removed = {}, nil, nil
	local scrollMenu = { ScrollBox = scroll }
	api.BaseScrollBoxEvents = { OnScroll = "scroll" }
	api.ProxyConvertableMixin = { ToProxy = function(owner) return owner.proxy end }
	api.hooksecurefunc = function(object, method, callback)
		assert(object == scroll and method == "RegisterCallback")
		observer = callback
	end
	function scroll:RegisterCallback(...) observer(self, ...) end
	function scroll:UnregisterCallback(event, owner) if event == "scroll" then removed = owner end end
	function submenu:AddMenuReleasedCallback(callback) self.release = callback end
	function submenu:EnumerateElementDescriptions() return ipairs({ row }) end
	function submenu:SetScrollMode(height) self.height = height end
	function submenu:CreateButton() return self end
	function submenu:CreateCheckbox(...)
		row = api.MenuTemplates.CreateCheckbox(...)
		return row
	end
	local menuProxy = {}
	api.MenuUtil.CreateContextMenu = function(owner, generate) generate(owner, submenu); return menuProxy end
	local button = {}
	compat.ApplyIconProfile = function(texture, value) button.icon, texture.profile = texture, value end
	function button:AttachTexture()
		local texture = {}
		function texture:SetSize(w, h) self.w, self.h = w, h end
		function texture:SetPoint(_, anchor) self.anchor = anchor end
		texture.SetAtlas = function(self, atlas) self.atlas = atlas end
		function texture:GetTexture() return self.atlas end
		function texture:SetTexture(value) self.texture = value end
		function texture:GetDrawLayer() return "ARTWORK", 0 end
		function texture:SetDrawLayer(layer) self.layer = layer end
		function texture:SetColorTexture() button.dash = self end
		return texture
	end
	function button:AttachFontString()
		return { SetPoint = function() end, SetHeight = function() end, SetTextToFit = function(_, text) button.text = text end }
	end
	local function render()
		button.dash, button.leftTexture2, button.icon = nil, nil, nil
		for _, fn in ipairs(row.initializers) do fn(button, row) end
	end
	local entries = selectionItem(api)
	local opened, proxy = compat.OpenSimpleContextMenu({}, "Selection", entries)
	check(opened and proxy == menuProxy, "Checkbox submenu opens and exposes its native menu proxy")
	equal(submenu.height, 320, "The scroll limit applies to the submenu")
	check(submenu.release and row, "Selection submenus install scroll cleanup after adding their children")
	for _, init in ipairs(row.initializers) do init(button, row, scrollMenu) end
	local owner = { ToProxy = api.ProxyConvertableMixin.ToProxy, proxy = scrollMenu }
	scroll:RegisterCallback("scroll", function() end, owner)
	scroll:RegisterCallback("scroll", function() end, { ToProxy = owner.ToProxy, proxy = {} })
	submenu.release(scrollMenu)
	check(removed == owner, "Only the native selection menu scroll callback is released")
	render()
	check(button.dash and button.dash.anchor == button.leftTexture1 and button.dash.w > button.dash.h,
		variant .. " mixed selection draws a horizontal line inside the box")
	for _, count in ipairs({ 2, 0, 1 }) do
		equal(row.callback() or row.response, api.MenuResponse.Refresh, "Native checkbox keeps its menu open")
		render()
		equal(button.text, "Team " .. count .. "/2", "The visible count updates during native refresh")
		equal(not not button.dash, count == 1, "The mixed marker follows the live state")
		local checked = button.leftTexture2 or button.leftTexture1
		equal(not not (checked.atlas and checked.atlas:find("checkmark", 1, true)), count == 2,
			"The rendered checkbox shows a checkmark only for a full selection")
		equal(row.text, button.text, "The native description matches the actual label")
		check(button.icon and button.icon.profile == profile and button.icon ~= button.dash, "The tag icon stays separate")
	end
	compat.OpenSimpleContextMenu({}, "Unrelated", { { type = "checkbox", text = "Plain" } })
	render()
	check(not button.dash and not button.icon and button.text == "Plain", "Another menu inherits no dash or icon")
end

testNativeCheckbox(forever .. "/Interface/AddOns", "Mainline")
testNativeCheckbox(classic .. "/Interface/AddOns", "Cata")
testNativeCheckbox(classic .. "/Interface/AddOns", "Vanilla")
if arg[4] then testNativeCheckbox(arg[4] .. "/AddOns", "Mainline") end

-- Exercise the old click handler too. It normally toggles its mark before the
-- callback, which cannot represent partial success or an unchanged selection.
do
	legacy.execute(between(read(classic, "Interface/AddOns/Blizzard_SharedXML/Classic/UIDropDownMenu.lua"),
		"function UIDropDownMenuButton_OnClick(", "function HideDropDownMenu("), "Classic dropdown click")
	local entries, item = selectionItem(env)
	local button = { noClickSound = true, SetText = function(self, text) self.text = text end }
	env.UIDropDownMenu_AddButton = function(info)
		for key, value in pairs(info) do button[key] = value end
	end
	local opened, proxy = legacy.BFL.OpenSimpleContextMenu({}, "CheckMenu", entries)
	check(opened and proxy == nil, "Legacy selection submenu opens without a native proxy")
	env.CheckMenu.initialize(env.CheckMenu, 2, button.menuList)
	check(button.keepShownOnClick and button.text:find("[-]", 1, true), "Legacy checkbox identifies a mixed selection")
	for _, marker in ipairs({ "[x]", "[ ]", "[-]" }) do
		env.UIDropDownMenuButton_OnClick(button)
		check(button.text:find(marker, 1, true) and button.text:find(item.text, 1, true), "Legacy state and count update")
	end
	local previous = button.text
	item.func = function() end
	env.UIDropDownMenuButton_OnClick(button)
	equal(button.text, previous, "An unsuccessful edit preserves the mixed marker")
	item.func = function() button.func = nil; button.text = "Reused" end
	env.UIDropDownMenuButton_OnClick(button)
	equal(button.text, "Reused", "A callback cannot repaint a reassigned legacy row")
end
io.write("[OK] Context menu sections smoke: " .. assertions .. " assertions (native Forever/Classic queue helpers and real legacy fallback; mocked widgets/C APIs)\n")
